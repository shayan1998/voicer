import Foundation
import Cocoa
import Carbon

public enum ShortcutOption: String, CaseIterable, Identifiable {
    case zSpace = "z+space"
    case optionSpace = "opt+space"
    case optionZ = "opt+z"
    case controlSpace = "ctrl+space"

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .zSpace: return "Z + Space"
        case .optionSpace: return "⌥ Option + Space"
        case .optionZ: return "⌥ Option + Z"
        case .controlSpace: return "⌃ Control + Space"
        }
    }
}

public final class HotkeyManager {
    private var eventTap: CFMachPort?
    private var runLoopSource: CFRunLoopSource?

    private var isZDown = false
    private var zDownTimestamp: TimeInterval = 0
    private var swallowedZChord = false

    public var shortcut: ShortcutOption {
        didSet {
            UserDefaults.standard.set(shortcut.rawValue, forKey: "VoicerShortcut")
        }
    }

    public var isPopupVisible: () -> Bool = { false }
    public var onTrigger: (() -> Void)?

    public init() {
        if let saved = UserDefaults.standard.string(forKey: "VoicerShortcut"),
           let opt = ShortcutOption(rawValue: saved) {
            self.shortcut = opt
        } else {
            self.shortcut = .zSpace
        }
    }

    deinit {
        stop()
    }

    @discardableResult
    public func start() -> Bool {
        stop()

        let mask = (1 << CGEventType.keyDown.rawValue) | (1 << CGEventType.keyUp.rawValue)
        let refcon = Unmanaged.passUnretained(self).toOpaque()

        guard let tap = CGEvent.tapCreate(
            tap: .cgSessionEventTap,
            place: .headInsertEventTap,
            options: .defaultTap,
            eventsOfInterest: CGEventMask(mask),
            callback: { proxy, type, event, refcon -> Unmanaged<CGEvent>? in
                guard let refcon else { return Unmanaged.passUnretained(event) }
                let manager = Unmanaged<HotkeyManager>.fromOpaque(refcon).takeUnretainedValue()
                return manager.handleEvent(proxy: proxy, type: type, event: event)
            },
            userInfo: refcon
        ) else {
            NSLog("[HotkeyManager] Failed to create CGEventTap (Accessibility permission needed).")
            return false
        }

        self.eventTap = tap
        let source = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, tap, 0)
        self.runLoopSource = source
        CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
        CGEvent.tapEnable(tap: tap, enable: true)
        return true
    }

    public func stop() {
        if let source = runLoopSource {
            CFRunLoopRemoveSource(CFRunLoopGetMain(), source, .commonModes)
            runLoopSource = nil
        }
        if let tap = eventTap {
            CGEvent.tapEnable(tap: tap, enable: false)
            CFMachPortInvalidate(tap)
            eventTap = nil
        }
        isZDown = false
        swallowedZChord = false
    }

    private func handleEvent(proxy: CGEventTapProxy, type: CGEventType, event: CGEvent) -> Unmanaged<CGEvent>? {
        if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
            if let tap = eventTap {
                CGEvent.tapEnable(tap: tap, enable: true)
            }
            return Unmanaged.passUnretained(event)
        }

        // Ignore synthetic events posted by our own PasteHelper / Backspace
        if event.getIntegerValueField(.eventSourceUserData) == 0x564F4943 {
            return Unmanaged.passUnretained(event)
        }

        let keyCode = event.getIntegerValueField(.keyboardEventKeycode)
        let isRepeat = event.getIntegerValueField(.keyboardEventAutorepeat) != 0
        let flags = event.flags.intersection([.maskCommand, .maskControl, .maskAlternate, .maskShift])

        switch shortcut {
        case .zSpace:
            return handleZSpace(type: type, keyCode: keyCode, isRepeat: isRepeat, flags: flags, event: event)

        case .optionSpace:
            if type == .keyDown && !isRepeat && keyCode == Int64(kVK_Space) && flags == .maskAlternate {
                DispatchQueue.main.async { [weak self] in self?.onTrigger?() }
                return nil
            }
            return Unmanaged.passUnretained(event)

        case .optionZ:
            if type == .keyDown && !isRepeat && keyCode == Int64(kVK_ANSI_Z) && flags == .maskAlternate {
                DispatchQueue.main.async { [weak self] in self?.onTrigger?() }
                return nil
            }
            return Unmanaged.passUnretained(event)

        case .controlSpace:
            if type == .keyDown && !isRepeat && keyCode == Int64(kVK_Space) && flags == .maskControl {
                DispatchQueue.main.async { [weak self] in self?.onTrigger?() }
                return nil
            }
            return Unmanaged.passUnretained(event)
        }
    }

    private func handleZSpace(
        type: CGEventType,
        keyCode: Int64,
        isRepeat: Bool,
        flags: CGEventFlags,
        event: CGEvent
    ) -> Unmanaged<CGEvent>? {
        let zKey = Int64(kVK_ANSI_Z)
        let spaceKey = Int64(kVK_Space)

        if keyCode == zKey {
            if type == .keyDown {
                if swallowedZChord {
                    return nil
                }
                if !isRepeat && flags.isEmpty {
                    isZDown = true
                    zDownTimestamp = ProcessInfo.processInfo.systemUptime
                }
            } else if type == .keyUp {
                isZDown = false
                if swallowedZChord {
                    swallowedZChord = false
                    return nil
                }
            }
            return Unmanaged.passUnretained(event)
        }

        if keyCode == spaceKey {
            if type == .keyDown && !isRepeat && isZDown && flags.isEmpty {
                let elapsed = ProcessInfo.processInfo.systemUptime - zDownTimestamp
                if elapsed < 0.65 {
                    swallowedZChord = true
                    let wasVisible = isPopupVisible()
                    DispatchQueue.main.async { [weak self] in
                        if !wasVisible {
                            // Erase the 'z' character that was typed right before Space
                            PasteHelper.sendBackspace()
                        }
                        self?.onTrigger?()
                    }
                    return nil
                }
            } else if type == .keyUp && swallowedZChord {
                return nil
            }
        }

        return Unmanaged.passUnretained(event)
    }
}
