import Foundation
import Cocoa
import Carbon

public enum PasteHelper {
    private static let syntheticTag: Int64 = 0x564F4943 // "VOIC"

    public static func sendBackspace() {
        guard let source = CGEventSource(stateID: .hidSystemState),
              let down = CGEvent(keyboardEventSource: source, virtualKey: CGKeyCode(kVK_Delete), keyDown: true),
              let up = CGEvent(keyboardEventSource: source, virtualKey: CGKeyCode(kVK_Delete), keyDown: false) else {
            return
        }
        down.setIntegerValueField(.eventSourceUserData, value: syntheticTag)
        up.setIntegerValueField(.eventSourceUserData, value: syntheticTag)
        down.post(tap: .cghidEventTap)
        up.post(tap: .cghidEventTap)
    }

    public static func pasteText(_ text: String, into previousApp: NSRunningApplication?) {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }

        let pasteboard = NSPasteboard.general
        let savedString = pasteboard.string(forType: .string)
        let savedChangeCount = pasteboard.changeCount

        pasteboard.clearContents()
        pasteboard.setString(trimmed, forType: .string)

        if let app = previousApp {
            app.activate(options: [])
        }

        DispatchQueue.main.asyncAfter(deadline: .now() + 0.14) {
            postCmdV()

            // Restore previous clipboard text after paste settles
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) {
                if let savedString, pasteboard.changeCount == savedChangeCount + 1 {
                    pasteboard.clearContents()
                    pasteboard.setString(savedString, forType: .string)
                }
            }
        }
    }

    private static func postCmdV() {
        guard let source = CGEventSource(stateID: .hidSystemState),
              let down = CGEvent(keyboardEventSource: source, virtualKey: CGKeyCode(kVK_ANSI_V), keyDown: true),
              let up = CGEvent(keyboardEventSource: source, virtualKey: CGKeyCode(kVK_ANSI_V), keyDown: false) else {
            return
        }
        down.flags = .maskCommand
        up.flags = .maskCommand
        down.setIntegerValueField(.eventSourceUserData, value: syntheticTag)
        up.setIntegerValueField(.eventSourceUserData, value: syntheticTag)
        down.post(tap: .cghidEventTap)
        up.post(tap: .cghidEventTap)
    }
}
