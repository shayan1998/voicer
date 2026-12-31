import Cocoa
import SwiftUI

@main
struct VoicerMain {
    static func main() {
        let args = CommandLine.arguments
        if let idx = args.firstIndex(of: "--render-preview"), idx + 1 < args.count {
            let outPath = args[idx + 1]
            let app = NSApplication.shared
            app.setActivationPolicy(.prohibited)
            renderPreviewImage(to: outPath)
            return
        }

        let app = NSApplication.shared
        app.setActivationPolicy(.accessory) // Menu bar app, no Dock icon
        let delegate = AppDelegate()
        app.delegate = delegate
        app.run()
    }

    @MainActor
    static func renderPreviewImage(to path: String) {
        let controller = AppController(previewMode: true)
        let preview = ZStack {
            LinearGradient(
                colors: [
                    Color(red: 0.03, green: 0.06, blue: 0.09),
                    Color(red: 0.05, green: 0.11, blue: 0.13),
                    Color(red: 0.06, green: 0.07, blue: 0.16)
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            Circle()
                .fill(Color(red: 0.06, green: 0.73, blue: 0.51).opacity(0.18))
                .frame(width: 280, height: 280)
                .blur(radius: 70)
                .offset(x: -170, y: -70)
            Circle()
                .fill(Color(red: 0.22, green: 0.24, blue: 0.72).opacity(0.22))
                .frame(width: 300, height: 300)
                .blur(radius: 75)
                .offset(x: 180, y: 80)

            PopupView(controller: controller)
        }
        .frame(width: 680, height: 360)
        .preferredColorScheme(.dark)

        let renderer = ImageRenderer(content: preview)
        renderer.scale = 2.0
        guard let nsImage = renderer.nsImage,
              let tiff = nsImage.tiffRepresentation,
              let rep = NSBitmapImageRep(data: tiff),
              let png = rep.representation(using: .png, properties: [:]) else {
            fputs("Failed to render preview PNG\n", stderr)
            exit(1)
        }
        do {
            let url = URL(fileURLWithPath: path)
            try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            try png.write(to: url)
            print("Saved preview to \(path)")
        } catch {
            fputs("Write error: \(error)\n", stderr)
            exit(1)
        }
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
