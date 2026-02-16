import AppKit
import ServiceManagement

// MARK: - OverlayManager

final class OverlayManager {
    private var overlayWindow: NSWindow?

    func findBuiltInNotchScreen() -> NSScreen? {
        for screen in NSScreen.screens {
            let screenNumber = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? CGDirectDisplayID ?? 0
            guard CGDisplayIsBuiltin(screenNumber) != 0 else { continue }
            if screen.safeAreaInsets.top > 0 {
                return screen
            }
        }
        return nil
    }

    func showOverlay() {
        guard let screen = findBuiltInNotchScreen() else { return }

        let menuBarHeight = screen.frame.height - screen.visibleFrame.height - screen.visibleFrame.origin.y + screen.frame.origin.y
        let overlayHeight = max(menuBarHeight, 32)

        let frame = NSRect(
            x: screen.frame.origin.x,
            y: screen.frame.origin.y + screen.frame.height - overlayHeight,
            width: screen.frame.width,
            height: overlayHeight
        )

        let window = NSWindow(
            contentRect: frame,
            styleMask: .borderless,
            backing: .buffered,
            defer: false
        )
        window.backgroundColor = .black
        window.isOpaque = true
        window.hasShadow = false
        window.ignoresMouseEvents = true
        window.level = NSWindow.Level(rawValue: 20)
        window.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle]
        window.orderFrontRegardless()

        overlayWindow = window
    }

    func hideOverlay() {
        overlayWindow?.orderOut(nil)
        overlayWindow = nil
    }

    func reconfigure() {
        hideOverlay()
        if UserDefaults.standard.bool(forKey: "overlayEnabled") {
            showOverlay()
        }
    }
}

// MARK: - AppDelegate

final class AppDelegate: NSObject, NSApplicationDelegate {
    private var statusItem: NSStatusItem!
    private let overlayManager = OverlayManager()

    func applicationDidFinishLaunching(_ notification: Notification) {
        if !UserDefaults.standard.contains(key: "overlayEnabled") {
            UserDefaults.standard.set(true, forKey: "overlayEnabled")
        }

        setupStatusItem()

        if UserDefaults.standard.bool(forKey: "overlayEnabled") {
            overlayManager.showOverlay()
        }

        NotificationCenter.default.addObserver(
            self,
            selector: #selector(screenDidChange),
            name: NSApplication.didChangeScreenParametersNotification,
            object: nil
        )

        NSWorkspace.shared.notificationCenter.addObserver(
            self,
            selector: #selector(spaceDidChange),
            name: NSWorkspace.activeSpaceDidChangeNotification,
            object: nil
        )
    }

    private func setupStatusItem() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        if let button = statusItem.button {
            button.image = NSImage(systemSymbolName: "rectangle.topthird.inset.filled", accessibilityDescription: "NotchBlack")
        }

        let menu = NSMenu()

        let toggleItem = NSMenuItem(title: "Overlay Enabled", action: #selector(toggleOverlay), keyEquivalent: "")
        toggleItem.target = self
        toggleItem.state = UserDefaults.standard.bool(forKey: "overlayEnabled") ? .on : .off
        menu.addItem(toggleItem)

        let loginItem = NSMenuItem(title: "Launch at Login", action: #selector(toggleLaunchAtLogin), keyEquivalent: "")
        loginItem.target = self
        loginItem.state = launchAtLoginEnabled() ? .on : .off
        menu.addItem(loginItem)

        menu.addItem(.separator())

        let quitItem = NSMenuItem(title: "Quit", action: #selector(quit), keyEquivalent: "q")
        quitItem.target = self
        menu.addItem(quitItem)

        statusItem.menu = menu
    }

    @objc private func toggleOverlay(_ sender: NSMenuItem) {
        let enabled = !UserDefaults.standard.bool(forKey: "overlayEnabled")
        UserDefaults.standard.set(enabled, forKey: "overlayEnabled")
        sender.state = enabled ? .on : .off

        if enabled {
            overlayManager.showOverlay()
        } else {
            overlayManager.hideOverlay()
        }
    }

    @objc private func toggleLaunchAtLogin(_ sender: NSMenuItem) {
        let service = SMAppService.mainApp
        do {
            if service.status == .enabled {
                try service.unregister()
                sender.state = .off
            } else {
                try service.register()
                sender.state = .on
            }
        } catch {
            NSLog("SMAppService error: \(error)")
        }
    }

    private func launchAtLoginEnabled() -> Bool {
        SMAppService.mainApp.status == .enabled
    }

    @objc private func quit(_ sender: NSMenuItem) {
        NSApplication.shared.terminate(nil)
    }

    @objc private func screenDidChange(_ notification: Notification) {
        overlayManager.reconfigure()
    }

    @objc private func spaceDidChange(_ notification: Notification) {
        overlayManager.reconfigure()
    }
}

// MARK: - UserDefaults helper

extension UserDefaults {
    func contains(key: String) -> Bool {
        object(forKey: key) != nil
    }
}

// MARK: - Main

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.run()
