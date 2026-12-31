import Cocoa
import SwiftUI

@main
struct VoicerMain {
    static func main() {
        let app = NSApplication.shared
        app.setActivationPolicy(.accessory) // Menu bar app, no Dock icon
        let delegate = AppDelegate()
        app.delegate = delegate
        app.run()
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    private var statusItem: NSStatusItem!
    private let controller = AppController()

    func applicationDidFinishLaunching(_ notification: Notification) {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        if let button = statusItem.button {
            button.image = NSImage(systemSymbolName: "waveform.circle.fill", accessibilityDescription: "Voicer")
            button.image?.isTemplate = true
        }

        controller.onMenuStateChanged = { [weak self] in
            self?.rebuildMenu()
        }
        rebuildMenu()
    }

    private func rebuildMenu() {
        let menu = NSMenu()

        let openItem = NSMenuItem(
            title: "شروع گفتار به متن (\(controller.hotkeyManager.shortcut.displayName))",
            action: #selector(openPopup),
            keyEquivalent: ""
        )
        openItem.target = self
        menu.addItem(openItem)

        menu.addItem(.separator())

        // Language submenu
        let langMenuItem = NSMenuItem(title: "زبان پیش‌فرض: \(controller.languageMode.label)", action: nil, keyEquivalent: "")
        let langSubmenu = NSMenu()
        for mode in LanguageMode.allCases {
            let item = NSMenuItem(title: mode.label, action: #selector(selectLanguage(_:)), keyEquivalent: "")
            item.target = self
            item.representedObject = mode.rawValue
            item.state = (mode == controller.languageMode) ? .on : .off
            langSubmenu.addItem(item)
        }
        langMenuItem.submenu = langSubmenu
        menu.addItem(langMenuItem)

        // Shortcut submenu
        let shortcutMenuItem = NSMenuItem(title: "شورت‌کات: \(controller.hotkeyManager.shortcut.displayName)", action: nil, keyEquivalent: "")
        let shortcutSubmenu = NSMenu()
        for opt in ShortcutOption.allCases {
            let item = NSMenuItem(title: opt.displayName, action: #selector(selectShortcut(_:)), keyEquivalent: "")
            item.target = self
            item.representedObject = opt.rawValue
            item.state = (opt == controller.hotkeyManager.shortcut) ? .on : .off
            shortcutSubmenu.addItem(item)
        }
        shortcutMenuItem.submenu = shortcutSubmenu
        menu.addItem(shortcutMenuItem)

        // Voice commands toggle
        let vcItem = NSMenuItem(
            title: "فرمان‌های صوتی (بفرست، پاک کن، خط جدید، لغو کن)",
            action: #selector(toggleVoiceCommands),
            keyEquivalent: ""
        )
        vcItem.target = self
        vcItem.state = controller.voiceCommandsEnabled ? .on : .off
        menu.addItem(vcItem)

        menu.addItem(.separator())

        // Permissions status
        let micStatus = PermissionManager.isMicrophoneGranted ? "✓ فعال" : "✗ نیاز به مجوز"
        let micItem = NSMenuItem(title: "میکروفون: \(micStatus)", action: #selector(openMicSettings), keyEquivalent: "")
        micItem.target = self
        menu.addItem(micItem)

        let accStatus = PermissionManager.isAccessibilityGranted ? "✓ فعال" : "✗ نیاز به مجوز"
        let accItem = NSMenuItem(title: "Accessibility (شورت‌کات و درج): \(accStatus)", action: #selector(openAccSettings), keyEquivalent: "")
        accItem.target = self
        menu.addItem(accItem)

        menu.addItem(.separator())

        let quitItem = NSMenuItem(title: "خروج از Voicer", action: #selector(quitApp), keyEquivalent: "q")
        quitItem.target = self
        menu.addItem(quitItem)

        statusItem.menu = menu
    }

    @objc private func openPopup() {
        controller.openPopupAndRecord()
    }

    @objc private func selectLanguage(_ sender: NSMenuItem) {
        if let raw = sender.representedObject as? String, let mode = LanguageMode(rawValue: raw) {
            controller.languageMode = mode
            controller.onLanguageModeChanged(mode)
        }
    }

    @objc private func selectShortcut(_ sender: NSMenuItem) {
        if let raw = sender.representedObject as? String, let opt = ShortcutOption(rawValue: raw) {
            controller.setShortcut(opt)
        }
    }

    @objc private func toggleVoiceCommands() {
        controller.toggleVoiceCommands()
    }

    @objc private func openMicSettings() {
        PermissionManager.openMicrophoneSettings()
    }

    @objc private func openAccSettings() {
        PermissionManager.openAccessibilitySettings()
    }

    @objc private func quitApp() {
        NSApp.terminate(nil)
    }
}
