import AppKit
import DockHopCore
import Foundation

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private let settings = SettingsStore()
    private lazy var windowMover = WindowMover(settings: settings)
    private var eventTap: DockEventTap?
    private var statusBarController: StatusBarController?
    private var permissionPollTimer: Timer?

    func applicationDidFinishLaunching(_ notification: Notification) {
        let tap = DockEventTap(settings: settings) { [weak self] hit in
            self?.windowMover.handleDockClick(hit)
        }
        self.eventTap = tap

        let statusBar = StatusBarController(
            settings: settings,
            isAccessibleProvider: { [weak self] in
                guard let self else { return false }
                return AccessibilityHelper.isTrusted() && (self.eventTap?.isRunning ?? false)
            },
            onRequestAccessibility: { [weak self] in
                _ = AccessibilityHelper.isTrusted(prompt: true)
                AccessibilityHelper.openAccessibilitySettings()
                self?.startPermissionPollingIfNeeded()
            },
            onOpenAccessibilitySettings: { [weak self] in
                AccessibilityHelper.openAccessibilitySettings()
                self?.startPermissionPollingIfNeeded()
            },
            onRefreshTap: { [weak self] in
                self?.ensureEventTapIfTrusted()
            }
        )
        self.statusBarController = statusBar

        settings.onChange = { [weak statusBar] in
            Task { @MainActor in
                statusBar?.refreshUI()
            }
        }

        if AccessibilityHelper.isTrusted() {
            ensureEventTapIfTrusted()
        } else {
            _ = AccessibilityHelper.isTrusted(prompt: true)
            startPermissionPollingIfNeeded()
        }

        statusBar.refreshUI()
    }

    func applicationWillTerminate(_ notification: Notification) {
        permissionPollTimer?.invalidate()
        permissionPollTimer = nil
        eventTap?.stop()
    }

    private func ensureEventTapIfTrusted() {
        guard AccessibilityHelper.isTrusted() else {
            startPermissionPollingIfNeeded()
            return
        }

        if eventTap?.start() == true {
            permissionPollTimer?.invalidate()
            permissionPollTimer = nil
        }
        statusBarController?.refreshUI()
    }

    private func startPermissionPollingIfNeeded() {
        guard permissionPollTimer == nil else { return }

        permissionPollTimer = Timer.scheduledTimer(withTimeInterval: 1.5, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                guard let self else { return }
                if AccessibilityHelper.isTrusted() {
                    self.ensureEventTapIfTrusted()
                }
            }
        }
    }
}
