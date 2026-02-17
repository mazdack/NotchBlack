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

        let menuBarHeight = screen.frame.maxY - screen.visibleFrame.maxY
        let notchExtra = screen.safeAreaInsets.top
        let overlayHeight = menuBarHeight + notchExtra

        let frame = NSRect(
            x: screen.frame.origin.x,
            y: screen.visibleFrame.maxY,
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
        window.level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.mainMenuWindow)))
        window.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle]
        window.orderBack(nil)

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

// MARK: - UpdateChecker

final class UpdateChecker {
    private static let repoAPIURL = "https://api.github.com/repos/mazdack/NotchBlack/releases/latest"

    func checkForUpdates(silent: Bool) {
        guard let url = URL(string: Self.repoAPIURL) else { return }

        var request = URLRequest(url: url)
        request.setValue("application/vnd.github.v3+json", forHTTPHeaderField: "Accept")

        URLSession.shared.dataTask(with: request) { data, _, error in
            DispatchQueue.main.async {
                self.handleResponse(data: data, error: error, silent: silent)
            }
        }.resume()
    }

    private func handleResponse(data: Data?, error: Error?, silent: Bool) {
        guard let data = data, error == nil,
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let tagName = json["tag_name"] as? String,
              let htmlURL = json["html_url"] as? String
        else {
            if !silent {
                showAlert(title: "Update Check Failed",
                          message: "Could not reach GitHub. Please check your internet connection.")
            }
            return
        }

        let remoteVersion = tagName.trimmingCharacters(in: CharacterSet(charactersIn: "vV"))
        let currentVersion = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "0.0.0"

        guard isVersion(remoteVersion, newerThan: currentVersion) else {
            if !silent {
                showAlert(title: "You're Up to Date",
                          message: "NotchBlack \(currentVersion) is the latest version.")
            }
            return
        }

        let releaseNotes = json["body"] as? String ?? ""
        let alert = NSAlert()
        alert.messageText = "NotchBlack \(remoteVersion) Available"
        alert.informativeText = "You have \(currentVersion).\n\n\(releaseNotes)"
        alert.alertStyle = .informational
        alert.addButton(withTitle: "Download")
        alert.addButton(withTitle: "Later")

        if alert.runModal() == .alertFirstButtonReturn,
           let url = URL(string: htmlURL) {
            NSWorkspace.shared.open(url)
        }
    }

    private func isVersion(_ remote: String, newerThan local: String) -> Bool {
        let r = remote.split(separator: ".").compactMap { Int($0) }
        let l = local.split(separator: ".").compactMap { Int($0) }
        for i in 0..<max(r.count, l.count) {
            let rv = i < r.count ? r[i] : 0
            let lv = i < l.count ? l[i] : 0
            if rv > lv { return true }
            if rv < lv { return false }
        }
        return false
    }

    private func showAlert(title: String, message: String) {
        let alert = NSAlert()
        alert.messageText = title
        alert.informativeText = message
        alert.alertStyle = .informational
        alert.runModal()
    }
}

// MARK: - AppDelegate

final class AppDelegate: NSObject, NSApplicationDelegate {
    private var statusItem: NSStatusItem!
    private let overlayManager = OverlayManager()
    private let updateChecker = UpdateChecker()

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

        updateChecker.checkForUpdates(silent: true)
    }

    func applicationWillTerminate(_ notification: Notification) {
        overlayManager.hideOverlay()
    }

    private func setupStatusItem() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        if let button = statusItem.button {
            button.image = NSImage(systemSymbolName: "rectangle.topthird.inset.fill", accessibilityDescription: "NotchBlack")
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

        let aboutItem = NSMenuItem(title: "About NotchBlack", action: #selector(showAbout), keyEquivalent: "")
        aboutItem.target = self
        menu.addItem(aboutItem)

        let updateItem = NSMenuItem(title: "Check for Updates...", action: #selector(checkForUpdates), keyEquivalent: "")
        updateItem.target = self
        menu.addItem(updateItem)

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

    @objc private func showAbout(_ sender: NSMenuItem) {
        let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "?"
        let alert = NSAlert()
        alert.messageText = "NotchBlack"
        alert.informativeText = "Version \(version)\n\nHide the MacBook notch with a black menu bar overlay.\n\nhttps://github.com/mazdack/NotchBlack"
        alert.alertStyle = .informational
        alert.icon = NSApp.applicationIconImage
        alert.addButton(withTitle: "OK")
        alert.addButton(withTitle: "Check for Updates")
        if alert.runModal() == .alertSecondButtonReturn {
            updateChecker.checkForUpdates(silent: false)
        }
    }

    @objc private func checkForUpdates(_ sender: NSMenuItem) {
        updateChecker.checkForUpdates(silent: false)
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
