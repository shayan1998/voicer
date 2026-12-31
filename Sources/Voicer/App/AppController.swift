import Foundation
import Cocoa
import SwiftUI

public final class AppController: ObservableObject {
    @Published public var text: String = ""
    @Published public var isRecording: Bool = false
    @Published public var isModelLoaded: Bool = false
    @Published public var isPanelVisible: Bool = false
    @Published public var audioLevel: Float = 0
    @Published public var languageMode: LanguageMode = .auto
    @Published public var detectedLanguage: String? = nil
    @Published public var errorMessage: String? = nil
    @Published public var voiceCommandsEnabled: Bool = true
    @Published public var commandToast: String? = nil
    public let isPreviewMode: Bool

    public var statusText: String {
        if !isModelLoaded { return "در حال بارگذاری مدل..." }
        if isRecording { return "در حال گوش دادن..." }
        return "آماده تأیید"
    }

    public let engine = TinyASREngine()
    public let recorder = AudioRecorder()
    public let hotkeyManager = HotkeyManager()

    private var panel: FloatingPanel?
    private var previousApp: NSRunningApplication?
    private var localKeyMonitor: Any?
    private var baseTextBeforeRecording: String = ""
    private var accessibilityPollTimer: Timer?
    private var pendingCommandWork: DispatchWorkItem?
    private var toastClearWork: DispatchWorkItem?

    public var onMenuStateChanged: (() -> Void)?

    public init(previewMode: Bool = false) {
        self.isPreviewMode = previewMode
        if previewMode {
            self.isModelLoaded = true
            self.isRecording = true
            self.isPanelVisible = true
            self.audioLevel = 0.72
            self.languageMode = .auto
            self.detectedLanguage = "fa"
            self.voiceCommandsEnabled = true
            self.text = "سلام! این متن به‌صورت کاملاً آفلاین و زنده با Voicer و مدل TinyASR تلگرام به متن تبدیل شده است."
            return
        }

        if let savedLang = UserDefaults.standard.string(forKey: "VoicerLanguageMode"),
           let mode = LanguageMode(rawValue: savedLang) {
            self.languageMode = mode
        }
        if UserDefaults.standard.object(forKey: "VoicerVoiceCommands") != nil {
            self.voiceCommandsEnabled = UserDefaults.standard.bool(forKey: "VoicerVoiceCommands")
        }

        setupEngine()
        setupRecorder()
        setupHotkey()
    }

    private func setupEngine() {
        engine.onUpdate = { [weak self] update in
            guard let self else { return }
            self.detectedLanguage = update.detectedLanguage
            let live = update.fullText
            if self.baseTextBeforeRecording.isEmpty {
                self.text = live
            } else if live.isEmpty {
                self.text = self.baseTextBeforeRecording
            } else if self.baseTextBeforeRecording.hasSuffix("\n") {
                self.text = self.baseTextBeforeRecording + live
            } else {
                self.text = self.baseTextBeforeRecording + " " + live
            }

            self.scheduleVoiceCommandCheck(liveText: live, isCommitted: update.partial.isEmpty && !update.committed.isEmpty)
        }

        engine.loadModels { [weak self] result in
            guard let self else { return }
            switch result {
            case .success:
                self.isModelLoaded = true
                self.errorMessage = nil
            case .failure(let err):
                self.isModelLoaded = false
                self.errorMessage = err.localizedDescription
            }
            self.onMenuStateChanged?()
        }
    }

    private func setupRecorder() {
        recorder.onSamples = { [weak self] samples in
            self?.engine.pushAudio(samples)
        }
        recorder.onLevel = { [weak self] level in
            self?.audioLevel = level
        }
    }

    private func setupHotkey() {
        hotkeyManager.isPopupVisible = { [weak self] in
            self?.panel?.isVisible ?? false
        }
        hotkeyManager.onTrigger = { [weak self] in
            self?.handleHotkeyTrigger()
        }

        if PermissionManager.isAccessibilityGranted {
            hotkeyManager.start()
        } else {
            PermissionManager.requestAccessibilityPrompt()
            startAccessibilityPolling()
        }
    }

    private func startAccessibilityPolling() {
        accessibilityPollTimer?.invalidate()
        accessibilityPollTimer = Timer.scheduledTimer(withTimeInterval: 2.0, repeats: true) { [weak self] timer in
            guard let self else { timer.invalidate(); return }
            if PermissionManager.isAccessibilityGranted {
                timer.invalidate()
                self.accessibilityPollTimer = nil
                self.hotkeyManager.start()
                self.errorMessage = nil
                self.onMenuStateChanged?()
            }
        }
    }

    public func setShortcut(_ option: ShortcutOption) {
        hotkeyManager.shortcut = option
        if PermissionManager.isAccessibilityGranted {
            hotkeyManager.start()
        }
        onMenuStateChanged?()
    }

    public func toggleVoiceCommands() {
        voiceCommandsEnabled.toggle()
        UserDefaults.standard.set(voiceCommandsEnabled, forKey: "VoicerVoiceCommands")
        if !voiceCommandsEnabled {
            pendingCommandWork?.cancel()
        }
        onMenuStateChanged?()
    }

    public func onLanguageModeChanged(_ mode: LanguageMode) {
        UserDefaults.standard.set(mode.rawValue, forKey: "VoicerLanguageMode")
        detectedLanguage = nil
        pendingCommandWork?.cancel()
        if isRecording {
            baseTextBeforeRecording = text.trimmingCharacters(in: .whitespacesAndNewlines)
            engine.startSession(mode: mode)
        }
        onMenuStateChanged?()
    }

    public func handleHotkeyTrigger() {
        if let panel, panel.isVisible {
            if isRecording {
                stopRecordingAndFinalize()
            } else {
                startRecording()
            }
        } else {
            openPopupAndRecord()
        }
    }

    public func openPopupAndRecord() {
        let front = NSWorkspace.shared.frontmostApplication
        if front?.bundleIdentifier != Bundle.main.bundleIdentifier {
            previousApp = front
        }

        ensurePanel()
        pendingCommandWork?.cancel()
        text = ""
        baseTextBeforeRecording = ""
        detectedLanguage = nil
        errorMessage = nil
        commandToast = nil

        panel?.positionOnActiveScreen()
        NSApp.activate(ignoringOtherApps: true)
        panel?.makeKeyAndOrderFront(nil)
        isPanelVisible = true
        installLocalKeyMonitor()

        startRecording()
    }

    public func toggleRecording() {
        if isRecording {
            stopRecordingAndFinalize()
        } else {
            startRecording()
        }
    }

    public func startRecording() {
        guard isModelLoaded else {
            errorMessage = "مدل‌ها هنوز در حال بارگذاری هستند..."
            return
        }

        PermissionManager.requestMicrophone { [weak self] granted in
            guard let self else { return }
            guard granted else {
                self.errorMessage = "لطفاً دسترسی میکروفون را در System Settings فعال کنید."
                return
            }

            self.errorMessage = nil
            self.pendingCommandWork?.cancel()
            self.baseTextBeforeRecording = self.text.trimmingCharacters(in: .whitespaces)
            self.detectedLanguage = nil
            self.engine.startSession(mode: self.languageMode)

            do {
                try self.recorder.start()
                self.isRecording = true
            } catch {
                self.errorMessage = error.localizedDescription
                self.isRecording = false
            }
        }
    }

    public func stopRecordingAndFinalize(completion: (() -> Void)? = nil) {
        pendingCommandWork?.cancel()
        guard isRecording else {
            completion?()
            return
        }
        recorder.stop()
        isRecording = false
        engine.finishSession { [weak self] _ in
            guard let self else { return }
            self.baseTextBeforeRecording = self.text.trimmingCharacters(in: .whitespaces)
            completion?()
        }
    }

    public func clearText() {
        pendingCommandWork?.cancel()
        text = ""
        baseTextBeforeRecording = ""
        detectedLanguage = nil
        if isRecording {
            engine.startSession(mode: languageMode)
        }
    }

    public func confirmAndPaste(overrideText: String? = nil) {
        pendingCommandWork?.cancel()
        let performPaste: () -> Void = { [weak self] in
            guard let self else { return }
            let source = overrideText ?? self.text
            let finalText = source.trimmingCharacters(in: .whitespacesAndNewlines)
            let targetApp = self.previousApp
            self.closePopup()
            if !finalText.isEmpty {
                PasteHelper.pasteText(finalText, into: targetApp)
            }
        }

        if let overrideText {
            // Voice command already stripped the command word; stop immediately without overwriting text
            recorder.stop()
            isRecording = false
            engine.cancelSession()
            let finalText = overrideText.trimmingCharacters(in: .whitespacesAndNewlines)
            let targetApp = previousApp
            closePopup()
            if !finalText.isEmpty {
                PasteHelper.pasteText(finalText, into: targetApp)
            }
            return
        }

        if isRecording {
            stopRecordingAndFinalize(completion: performPaste)
        } else {
            performPaste()
        }
    }

    public func cancel() {
        pendingCommandWork?.cancel()
        recorder.stop()
        isRecording = false
        engine.cancelSession()
        let targetApp = previousApp
        closePopup()
        targetApp?.activate(options: [])
    }

    // MARK: - Voice Commands

    private func scheduleVoiceCommandCheck(liveText: String, isCommitted: Bool) {
        pendingCommandWork?.cancel()
        guard voiceCommandsEnabled, isRecording, isPanelVisible else { return }
        guard let match = VoiceCommandParser.match(in: liveText) else { return }

        // Combine baseTextBeforeRecording with the cleaned live text
        let combinedCleaned: String
        if baseTextBeforeRecording.isEmpty {
            combinedCleaned = match.cleanedText
        } else if match.cleanedText.isEmpty {
            combinedCleaned = baseTextBeforeRecording
        } else if baseTextBeforeRecording.hasSuffix("\n") {
            combinedCleaned = baseTextBeforeRecording + match.cleanedText
        } else {
            combinedCleaned = baseTextBeforeRecording + " " + match.cleanedText
        }

        let delay: TimeInterval = isCommitted ? 0.15 : 0.65
        let work = DispatchWorkItem { [weak self] in
            guard let self, self.isRecording, self.isPanelVisible else { return }
            self.executeVoiceCommand(match.command, cleanedFullText: combinedCleaned)
        }
        pendingCommandWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: work)
    }

    private func executeVoiceCommand(_ command: VoiceCommand, cleanedFullText: String) {
        showToast(command.toastMessage)

        switch command {
        case .confirmAndSend:
            self.text = cleanedFullText
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.18) { [weak self] in
                self?.confirmAndPaste(overrideText: cleanedFullText)
            }

        case .clearAll:
            clearText()

        case .deleteLastWord:
            let words = cleanedFullText.split(whereSeparator: { $0.isWhitespace })
            let updated = words.dropLast().joined(separator: " ")
            self.text = updated
            self.baseTextBeforeRecording = updated
            self.engine.startSession(mode: self.languageMode)

        case .newLine:
            let updated = cleanedFullText.isEmpty ? "" : (cleanedFullText + "\n")
            self.text = updated
            self.baseTextBeforeRecording = updated
            self.engine.startSession(mode: self.languageMode)

        case .cancel:
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) { [weak self] in
                self?.cancel()
            }
        }
    }

    private func showToast(_ message: String) {
        toastClearWork?.cancel()
        commandToast = message
        let work = DispatchWorkItem { [weak self] in
            self?.commandToast = nil
        }
        toastClearWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.4, execute: work)
    }

    // MARK: - Window Management

    private func closePopup() {
        removeLocalKeyMonitor()
        isPanelVisible = false
        panel?.orderOut(nil)
    }

    private func ensurePanel() {
        if panel == nil {
            let view = PopupView(controller: self)
            let p = FloatingPanel(contentRect: NSRect(x: 0, y: 0, width: 560, height: 260), rootView: view)
            p.onEscape = { [weak self] in self?.cancel() }
            panel = p
        }
    }

    private func installLocalKeyMonitor() {
        removeLocalKeyMonitor()
        localKeyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard let self, self.panel?.isVisible == true else { return event }

            // Escape -> cancel
            if event.keyCode == 53 {
                self.cancel()
                return nil
            }

            // Return / Enter (without Shift) -> confirm & paste
            if (event.keyCode == 36 || event.keyCode == 76) && !event.modifierFlags.contains(.shift) {
                self.confirmAndPaste()
                return nil
            }

            return event
        }
    }

    private func removeLocalKeyMonitor() {
        if let monitor = localKeyMonitor {
            NSEvent.removeMonitor(monitor)
            localKeyMonitor = nil
        }
    }
}
