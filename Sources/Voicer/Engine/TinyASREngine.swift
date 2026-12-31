import Foundation
import CTinyASR

public enum LanguageMode: String, CaseIterable, Identifiable {
    case auto = "auto"
    case persian = "fa"
    case english = "en"

    public var id: String { rawValue }

    public var label: String {
        switch self {
        case .auto: return "Auto"
        case .persian: return "فارسی"
        case .english: return "EN"
        }
    }
}

public struct TranscriptUpdate {
    public let committed: String
    public let partial: String
    public let detectedLanguage: String?

    public var fullText: String {
        if committed.isEmpty { return partial }
        if partial.isEmpty { return committed }
        return committed + " " + partial
    }
}

private struct ASREvent: Decodable {
    let type: String
    let words: [ASRWord]?
    let open: [ASRWord]?
    let tail: [ASRWord]?
}

private struct ASRWord: Decodable {
    let text: String
    let join: Bool?
}

public final class TinyASREngine {
    private let queue = DispatchQueue(label: "com.voicer.tinyasr", qos: .userInitiated)

    private var faModel: OpaquePointer?
    private var enFaModel: OpaquePointer?
    private var lidModel: OpaquePointer?
    private var session: OpaquePointer?

    private var currentMode: LanguageMode = .auto
    private var activeLanguage: String?
    private var autoBuffer: [Float] = []
    private var lastAutoCheckSamples: Int = 0

    private var committedWords: [ASRWord] = []
    private var partialWords: [ASRWord] = []

    public private(set) var isLoaded = false
    public var onUpdate: ((TranscriptUpdate) -> Void)?
    public var onStatusChange: ((String) -> Void)?

    public init() {}

    deinit {
        queue.sync {
            if let s = session { tinyasr_session_free(s) }
            if let m = faModel { tinyasr_free(m) }
            if let m = enFaModel { tinyasr_free(m) }
            if let l = lidModel { tinylid_free(l) }
        }
    }

    public static func locateModelsDirectory() -> URL? {
        let fm = FileManager.default
        var candidates: [URL] = []

        if let resURL = Bundle.main.resourceURL {
            candidates.append(resURL.appendingPathComponent("models"))
        }
        candidates.append(URL(fileURLWithPath: fm.currentDirectoryPath).appendingPathComponent("models"))
        if let appSupport = fm.urls(for: .applicationSupportDirectory, in: .userDomainMask).first {
            candidates.append(appSupport.appendingPathComponent("Voicer/models"))
        }

        for dir in candidates {
            let vad = dir.appendingPathComponent("silero_vad.onnx")
            let enFa = dir.appendingPathComponent("en-fa.tzf")
            let fa = dir.appendingPathComponent("fa.tzf")
            if fm.fileExists(atPath: vad.path) && (fm.fileExists(atPath: enFa.path) || fm.fileExists(atPath: fa.path)) {
                return dir
            }
        }
        return nil
    }

    public func loadModels(completion: @escaping (Result<Void, Error>) -> Void) {
        queue.async { [weak self] in
            guard let self else { return }
            guard let dir = Self.locateModelsDirectory() else {
                let err = NSError(
                    domain: "TinyASREngine",
                    code: 1,
                    userInfo: [NSLocalizedDescriptionKey: "مدل‌های TinyASR پیدا نشدند. لطفاً فایل‌های مدل را در پوشه models قرار دهید."]
                )
                DispatchQueue.main.async { completion(.failure(err)) }
                return
            }

            let vadPath = dir.appendingPathComponent("silero_vad.onnx").path
            let faPath = dir.appendingPathComponent("fa.tzf").path
            let enFaPath = dir.appendingPathComponent("en-fa.tzf").path
            let lidPath = dir.appendingPathComponent("tinylid.bin").path

            var errBuf = [CChar](repeating: 0, count: 512)
            let fm = FileManager.default

            if fm.fileExists(atPath: faPath) {
                self.faModel = tinyasr_load_file(faPath, vadPath, &errBuf, errBuf.count)
                if let m = self.faModel {
                    voicer_tinyasr_use_gcd(m, 0)
                } else {
                    let msg = String(cString: errBuf)
                    NSLog("[TinyASR] Failed to load fa.tzf: %@", msg)
                }
            }

            if fm.fileExists(atPath: enFaPath) {
                self.enFaModel = tinyasr_load_file(enFaPath, vadPath, &errBuf, errBuf.count)
                if let m = self.enFaModel {
                    voicer_tinyasr_use_gcd(m, 0)
                } else {
                    let msg = String(cString: errBuf)
                    NSLog("[TinyASR] Failed to load en-fa.tzf: %@", msg)
                }
            }

            if fm.fileExists(atPath: lidPath),
               let lidData = try? Data(contentsOf: URL(fileURLWithPath: lidPath)),
               let vadData = try? Data(contentsOf: URL(fileURLWithPath: vadPath)) {
                self.lidModel = lidData.withUnsafeBytes { rawBuf -> OpaquePointer? in
                    guard let base = rawBuf.bindMemory(to: UInt8.self).baseAddress else { return nil }
                    return tinylid_load(base, lidData.count)
                }
                if let lid = self.lidModel {
                    vadData.withUnsafeBytes { rawBuf in
                        if let base = rawBuf.bindMemory(to: UInt8.self).baseAddress {
                            _ = tinylid_set_vad(lid, base, vadData.count)
                        }
                    }
                    voicer_tinylid_use_gcd(lid, 0)
                }
            }

            if self.faModel == nil && self.enFaModel == nil {
                let msg = String(cString: errBuf)
                let err = NSError(
                    domain: "TinyASREngine",
                    code: 2,
                    userInfo: [NSLocalizedDescriptionKey: "خطا در بارگذاری مدل TinyASR: \(msg)"]
                )
                DispatchQueue.main.async { completion(.failure(err)) }
                return
            }

            self.isLoaded = true
            DispatchQueue.main.async { completion(.success(())) }
        }
    }

    public func startSession(mode: LanguageMode) {
        queue.async { [weak self] in
            guard let self else { return }
            self.cleanupSessionLocked()
            self.currentMode = mode
            self.committedWords = []
            self.partialWords = []
            self.autoBuffer = []
            self.lastAutoCheckSamples = 0
            self.activeLanguage = nil

            switch mode {
            case .persian:
                self.openSessionLocked(lang: "fa")
            case .english:
                self.openSessionLocked(lang: "en")
            case .auto:
                if self.lidModel == nil {
                    // Fallback to Persian if tinylid is unavailable
                    self.openSessionLocked(lang: "fa")
                }
            }
        }
    }

    public func pushAudio(_ samples: [Float]) {
        guard !samples.isEmpty else { return }
        queue.async { [weak self] in
            guard let self else { return }
            if let s = self.session {
                self.feedSessionLocked(s, samples: samples)
                return
            }

            guard self.currentMode == .auto, let lid = self.lidModel else { return }
            self.autoBuffer.append(contentsOf: samples)

            // Wait until at least 1.0s of audio, then check every 0.4s until speech is detected (max 2.5s)
            let sampleRate = 16000
            let minSamples = sampleRate // 1.0s
            let stepSamples = 6400      // 0.4s
            let maxSamples = sampleRate * 5 / 2 // 2.5s

            guard self.autoBuffer.count >= minSamples,
                  self.autoBuffer.count - self.lastAutoCheckSamples >= stepSamples else {
                return
            }
            self.lastAutoCheckSamples = self.autoBuffer.count

            if let detected = self.detectLanguageLocked(lid: lid, samples: self.autoBuffer) {
                self.openSessionLocked(lang: detected)
                if let s = self.session {
                    self.feedSessionLocked(s, samples: self.autoBuffer)
                }
                self.autoBuffer.removeAll(keepingCapacity: false)
            } else if self.autoBuffer.count >= maxSamples {
                // Default to Persian if LID still hears no clear speech after 2.5s
                self.openSessionLocked(lang: "fa")
                if let s = self.session {
                    self.feedSessionLocked(s, samples: self.autoBuffer)
                }
                self.autoBuffer.removeAll(keepingCapacity: false)
            }
        }
    }

    public func finishSession(completion: ((TranscriptUpdate) -> Void)? = nil) {
        queue.async { [weak self] in
            guard let self else { return }

            // If still in auto-detection phase with buffered audio, detect now and transcribe
            if self.session == nil, !self.autoBuffer.isEmpty {
                let detected: String
                if let lid = self.lidModel, let lang = self.detectLanguageLocked(lid: lid, samples: self.autoBuffer) {
                    detected = lang
                } else {
                    detected = "fa"
                }
                self.openSessionLocked(lang: detected)
                if let s = self.session {
                    self.feedSessionLocked(s, samples: self.autoBuffer)
                }
                self.autoBuffer.removeAll(keepingCapacity: false)
            }

            if let s = self.session {
                if let cStr = tinyasr_session_finish(s) {
                    self.processEventsJSONLocked(String(cString: cStr))
                }
                tinyasr_session_free(s)
                self.session = nil
            }

            let finalUpdate = self.makeUpdateLocked()
            DispatchQueue.main.async {
                self.onUpdate?(finalUpdate)
                completion?(finalUpdate)
            }
        }
    }

    public func cancelSession() {
        queue.async { [weak self] in
            self?.cleanupSessionLocked()
            self?.autoBuffer.removeAll(keepingCapacity: false)
            self?.committedWords = []
            self?.partialWords = []
        }
    }

    // MARK: - Private helpers (must run on `queue`)

    private func cleanupSessionLocked() {
        if let s = session {
            tinyasr_session_free(s)
            session = nil
        }
    }

    private func openSessionLocked(lang: String) {
        let model: OpaquePointer?
        if lang == "fa" {
            model = faModel ?? enFaModel
        } else {
            model = enFaModel ?? faModel
        }
        guard let model else { return }

        var errBuf = [CChar](repeating: 0, count: 512)
        let s = tinyasr_session_new(model, lang, nil, 4, 0, &errBuf, errBuf.count)
        if let s {
            self.session = s
            self.activeLanguage = lang
            let update = self.makeUpdateLocked()
            DispatchQueue.main.async {
                self.onUpdate?(update)
            }
        } else {
            let msg = String(cString: errBuf)
            NSLog("[TinyASR] tinyasr_session_new(%@) failed: %@", lang, msg)
        }
    }

    private func detectLanguageLocked(lid: OpaquePointer, samples: [Float]) -> String? {
        var langBuf = [CChar](repeating: 0, count: 32)
        var prob: Float = 0
        let res = samples.withUnsafeBufferPointer { ptr -> Int32 in
            guard let base = ptr.baseAddress else { return -1 }
            return tinylid_detect(lid, base, ptr.count, "fa,en", &langBuf, langBuf.count, &prob)
        }
        if res == 1 {
            let code = String(cString: langBuf).lowercased()
            if code.hasPrefix("en") { return "en" }
            if code.hasPrefix("fa") { return "fa" }
            return code.isEmpty ? nil : code
        }
        return nil
    }

    private func feedSessionLocked(_ s: OpaquePointer, samples: [Float]) {
        let cStr = samples.withUnsafeBufferPointer { ptr -> UnsafePointer<CChar>? in
            guard let base = ptr.baseAddress else { return nil }
            return tinyasr_session_push(s, base, ptr.count)
        }
        if let cStr {
            let jsonStr = String(cString: cStr)
            if self.processEventsJSONLocked(jsonStr) {
                let update = self.makeUpdateLocked()
                DispatchQueue.main.async {
                    self.onUpdate?(update)
                }
            }
        }
    }

    @discardableResult
    private func processEventsJSONLocked(_ jsonStr: String) -> Bool {
        guard let data = jsonStr.data(using: .utf8),
              let events = try? JSONDecoder().decode([ASREvent].self, from: data),
              !events.isEmpty else {
            return false
        }

        var changed = false
        for event in events {
            switch event.type {
            case "commit":
                if let words = event.words, !words.isEmpty {
                    committedWords.append(contentsOf: words)
                    partialWords = []
                    changed = true
                }
            case "replace":
                if let words = event.words {
                    committedWords = words
                    partialWords = []
                    changed = true
                }
            case "partial":
                var combined: [ASRWord] = []
                if let open = event.open { combined.append(contentsOf: open) }
                if let tail = event.tail { combined.append(contentsOf: tail) }
                partialWords = combined
                changed = true
            default:
                break
            }
        }
        return changed
    }

    private func makeUpdateLocked() -> TranscriptUpdate {
        TranscriptUpdate(
            committed: Self.joinWords(committedWords),
            partial: Self.joinWords(partialWords),
            detectedLanguage: activeLanguage
        )
    }

    private static func joinWords(_ words: [ASRWord]) -> String {
        var result = ""
        for word in words {
            if word.text.isEmpty { continue }
            if result.isEmpty || word.join == true {
                result += word.text
            } else if result.hasSuffix("\n") {
                result += word.text
            } else {
                result += " " + word.text
            }
        }
        return result.trimmingCharacters(in: .whitespaces)
    }
}
