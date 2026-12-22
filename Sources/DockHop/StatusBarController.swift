import AppKit
import DockHopCore
import Foundation

/// Owns the macOS menu bar status item and its interactive settings menu.
@MainActor
final class StatusBarController: NSObject, NSMenuDelegate {
    private let statusItem: NSStatusItem
    private let menu: NSMenu
    private let settings: SettingsStore
    private let isAccessibleProvider: () -> Bool
    private let onRequestAccessibility: () -> Void
    private let onOpenAccessibilitySettings: () -> Void
    private let onRefreshTap: () -> Void

    init(
        settings: SettingsStore,
        isAccessibleProvider: @escaping () -> Bool,
        onRequestAccessibility: @escaping () -> Void,
        onOpenAccessibilitySettings: @escaping () -> Void,
        onRefreshTap: @escaping () -> Void
    ) {
        self.statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        self.menu = NSMenu()
        self.settings = settings
        self.isAccessibleProvider = isAccessibleProvider
        self.onRequestAccessibility = onRequestAccessibility
        self.onOpenAccessibilitySettings = onOpenAccessibilitySettings
        self.onRefreshTap = onRefreshTap
        super.init()

        menu.delegate = self
        statusItem.menu = menu
        configureButton()
        rebuildMenu()
    }

    func refreshUI() {
        configureButton()
        rebuildMenu()
    }

    // MARK: - NSMenuDelegate

    func menuWillOpen(_ menu: NSMenu) {
        onRefreshTap()
        refreshUI()
    }

    // MARK: - Private UI Setup

    private func configureButton() {
        guard let button = statusItem.button else { return }
        button.image = MenuBarIcon.makeTemplateImage()

        let trusted = isAccessibleProvider()
        let active = trusted && settings.isEnabled
        button.appearsDisabled = !active

        if !trusted {
            button.toolTip = "DockHop — Accessibility Permission Required"
        } else if settings.isEnabled {
            button.toolTip = "DockHop — \(settings.trigger.shortDescription) a Dock icon to pull it here"
        } else {
            button.toolTip = "DockHop — Paused"
        }
    }

    private func rebuildMenu() {
        menu.removeAllItems()

        let trusted = isAccessibleProvider()

        if !trusted {
            let warning = NSMenuItem(title: "Accessibility Permission Required", action: nil, keyEquivalent: "")
            warning.isEnabled = false
            menu.addItem(warning)

            let grantItem = NSMenuItem(
                title: "Grant Accessibility Access…",
                action: #selector(handleGrantAccessibility),
                keyEquivalent: ""
            )
            grantItem.target = self
            menu.addItem(grantItem)

            let settingsItem = NSMenuItem(
                title: "Open Privacy & Security Settings…",
                action: #selector(handleOpenAccessibilitySettings),
                keyEquivalent: ""
            )
            settingsItem.target = self
            menu.addItem(settingsItem)
        } else {
            let statusText = settings.isEnabled
                ? "Active — \(settings.trigger.shortDescription) a Dock icon"
                : "Paused"
            let statusLine = NSMenuItem(title: statusText, action: nil, keyEquivalent: "")
            statusLine.isEnabled = false
            menu.addItem(statusLine)
        }

        menu.addItem(.separator())

        let enabledItem = NSMenuItem(title: "Enabled", action: #selector(handleToggleEnabled), keyEquivalent: "")
        enabledItem.target = self
        enabledItem.state = settings.isEnabled ? .on : .off
        menu.addItem(enabledItem)

        menu.addItem(.separator())

        let triggerHeader = makeSectionHeader("Trigger")
        menu.addItem(triggerHeader)

        for trigger in DockTrigger.allCases {
            let item = NSMenuItem(
                title: trigger.displayName,
                action: #selector(handleSelectTrigger(_:)),
                keyEquivalent: ""
            )
            item.target = self
            item.representedObject = trigger.rawValue
            item.state = (settings.trigger == trigger) ? .on : .off
            menu.addItem(item)
        }

        menu.addItem(.separator())

        let scopeHeader = makeSectionHeader("Windows to Move")
        menu.addItem(scopeHeader)

        for scope in WindowMoveScope.allCases {
            let item = NSMenuItem(
                title: scope.displayName,
                action: #selector(handleSelectWindowScope(_:)),
                keyEquivalent: ""
            )
            item.target = self
            item.representedObject = scope.rawValue
            item.state = (settings.windowScope == scope) ? .on : .off
            menu.addItem(item)
        }

        menu.addItem(.separator())

        let launchItem = NSMenuItem(
            title: "Launch at Login",
            action: #selector(handleToggleLaunchAtLogin),
            keyEquivalent: ""
        )
        launchItem.target = self
        launchItem.state = LaunchAtLoginManager.isEnabled ? .on : .off
        menu.addItem(launchItem)

        menu.addItem(.separator())

        let aboutItem = NSMenuItem(title: "About DockHop", action: #selector(handleAbout), keyEquivalent: "")
        aboutItem.target = self
        menu.addItem(aboutItem)

        let quitItem = NSMenuItem(title: "Quit DockHop", action: #selector(handleQuit), keyEquivalent: "q")
        quitItem.target = self
        menu.addItem(quitItem)
    }

    private func makeSectionHeader(_ title: String) -> NSMenuItem {
        if #available(macOS 14.0, *) {
            return NSMenuItem.sectionHeader(title: title)
        }
        let item = NSMenuItem(title: title, action: nil, keyEquivalent: "")
        item.isEnabled = false
        return item
    }

    // MARK: - Actions

    @objc private func handleGrantAccessibility() {
        onRequestAccessibility()
    }

    @objc private func handleOpenAccessibilitySettings() {
        onOpenAccessibilitySettings()
    }

    @objc private func handleToggleEnabled() {
        settings.isEnabled.toggle()
        refreshUI()
    }

    @objc private func handleSelectTrigger(_ sender: NSMenuItem) {
        guard
            let rawValue = sender.representedObject as? String,
            let trigger = DockTrigger(rawValue: rawValue)
        else {
            return
        }
        settings.trigger = trigger
        refreshUI()
    }

    @objc private func handleSelectWindowScope(_ sender: NSMenuItem) {
        guard
            let rawValue = sender.representedObject as? String,
            let scope = WindowMoveScope(rawValue: rawValue)
        else {
            return
        }
        settings.windowScope = scope
        refreshUI()
    }

    @objc private func handleToggleLaunchAtLogin() {
        LaunchAtLoginManager.toggle()
        refreshUI()
    }

    @objc private func handleAbout() {
        let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.0.0"
        let alert = NSAlert()
        alert.alertStyle = .informational
        alert.messageText = "DockHop \(version)"
        alert.informativeText =
            "\(settings.trigger.shortDescription) any app icon in the Dock to activate it and pull its window(s) onto the Dock's monitor, preserving relative position and size.\n\nNote: Native macOS Full Screen windows live on dedicated Spaces and cannot be moved without exiting Full Screen."
        alert.addButton(withTitle: "OK")
        NSApp.activate(ignoringOtherApps: true)
        alert.runModal()
    }

    @objc private func handleQuit() {
        NSApp.terminate(nil)
    }
}
