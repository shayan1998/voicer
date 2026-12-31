import Foundation

public enum VoiceCommand: Equatable {
    case confirmAndSend
    case clearAll
    case deleteLastWord
    case newLine
    case cancel

    public var toastMessage: String {
        switch self {
        case .confirmAndSend: return "✨ ارسال و درج..."
        case .clearAll: return "✨ متن پاک شد"
        case .deleteLastWord: return "✨ کلمه آخر حذف شد"
        case .newLine: return "✨ خط جدید"
        case .cancel: return "✨ لغو شد"
        }
    }
}

public struct VoiceCommandMatch {
    public let command: VoiceCommand
    public let cleanedText: String
}

public enum VoiceCommandParser {
    private static let rules: [(phrases: [String], command: VoiceCommand)] = [
        // Order longer phrases before shorter ones so they match first
        (["همه رو پاک کن", "همه را پاک کن", "پاکش کن", "پاک کن", "clear all", "delete all", "clear text"], .clearAll),
        (["کلمه آخر رو پاک کن", "کلمه اخر رو پاک کن", "حذف کلمه آخر", "delete last word", "undo"], .deleteLastWord),
        (["ارسال کن", "تایید کن", "تأیید کن", "بفرست", "بنویس", "send it", "paste it", "submit"], .confirmAndSend),
        (["برو خط بعد", "خط جدید", "خط بعدی", "new line"], .newLine),
        (["لغو کن", "کنسل کن", "ببند", "cancel", "close window"], .cancel)
    ]

    private static let trailingPunctuation = CharacterSet.whitespacesAndNewlines
        .union(CharacterSet(charactersIn: ".,!?;:،؛؟…\"'«»()"))

    public static func match(in text: String) -> VoiceCommandMatch? {
        let trimmed = text.trimmingCharacters(in: trailingPunctuation)
        guard !trimmed.isEmpty else { return nil }

        // Split original text into tokens while keeping exact character ranges
        let normalizedTokens = tokenizeNormalized(trimmed)
        guard !normalizedTokens.isEmpty else { return nil }

        for rule in rules {
            for phrase in rule.phrases {
                let phraseTokens = normalize(phrase)
                    .split(separator: " ")
                    .map(String.init)
                guard !phraseTokens.isEmpty, normalizedTokens.count >= phraseTokens.count else {
                    continue
                }

                let tail = normalizedTokens.suffix(phraseTokens.count).map(\.norm)
                if tail == phraseTokens {
                    let cutIndex = normalizedTokens[normalizedTokens.count - phraseTokens.count].range.lowerBound
                    let prefix = String(trimmed[..<cutIndex])
                        .trimmingCharacters(in: CharacterSet.whitespacesAndNewlines.union(CharacterSet(charactersIn: "،,;")))
                    return VoiceCommandMatch(command: rule.command, cleanedText: prefix)
                }
            }
        }
        return nil
    }

    private struct Token {
        let norm: String
        let range: Range<String.Index>
    }

    private static func tokenizeNormalized(_ text: String) -> [Token] {
        var tokens: [Token] = []
        var idx = text.startIndex
        let sepSet = CharacterSet.whitespacesAndNewlines.union(CharacterSet(charactersIn: "\u{200C}"))

        while idx < text.endIndex {
            // Skip separators
            while idx < text.endIndex, text[idx].unicodeScalars.allSatisfy({ sepSet.contains($0) }) {
                idx = text.index(after: idx)
            }
            guard idx < text.endIndex else { break }
            let start = idx
            while idx < text.endIndex, !text[idx].unicodeScalars.allSatisfy({ sepSet.contains($0) }) {
                idx = text.index(after: idx)
            }
            let raw = String(text[start..<idx])
            let cleaned = normalize(raw)
            if !cleaned.isEmpty {
                tokens.append(Token(norm: cleaned, range: start..<idx))
            }
        }
        return tokens
    }

    private static func normalize(_ s: String) -> String {
        let stripped = s.trimmingCharacters(in: trailingPunctuation)
        return stripped
            .lowercased()
            .replacingOccurrences(of: "ي", with: "ی")
            .replacingOccurrences(of: "ك", with: "ک")
            .replacingOccurrences(of: "أ", with: "ا")
            .replacingOccurrences(of: "إ", with: "ا")
            .replacingOccurrences(of: "ة", with: "ه")
            .replacingOccurrences(of: "\u{200C}", with: " ")
            .replacingOccurrences(of: "‌", with: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
