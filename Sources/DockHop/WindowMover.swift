@preconcurrency import ApplicationServices
import AppKit
import DockHopCore
import Foundation

/// Activates a clicked Dock application and moves its window(s) onto the monitor where the Dock
/// was clicked, preserving relative position and size within the target display's visible area.
@MainActor
final class WindowMover {
    private static let enhancedUIAttribute = "AXEnhancedUserInterface"
    private static let fullScreenAttribute = "AXFullScreen"

    private let settings: SettingsStore

    init(settings: SettingsStore) {
        self.settings = settings
    }

    func handleDockClick(_ hit: DockAppHit) {
        let screens = currentScreenGeometries()
        guard let targetScreen = WindowGeometry.screen(containing: hit.clickLocation, in: screens) else {
            return
        }

        let scope = settings.windowScope

        if let runningApp = findRunningApplication(for: hit) {
            if runningApp.bundleIdentifier == Bundle.main.bundleIdentifier {
                return
            }
            moveRunningApp(runningApp, fallbackURL: hit.bundleURL, to: targetScreen, screens: screens, scope: scope)
        } else if let bundleURL = hit.bundleURL {
            launchAndMoveApp(at: bundleURL, to: targetScreen, scope: scope)
        }
    }

    // MARK: - Screen Conversion

    private func currentScreenGeometries() -> [ScreenGeometry] {
        let nsScreens = NSScreen.screens
        guard !nsScreens.isEmpty else { return [] }

        let primaryHeight = nsScreens.first(where: { $0.frame.origin == .zero })?.frame.height
            ?? nsScreens[0].frame.height

        return nsScreens.enumerated().map { index, screen in
            let screenID = (screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.uint32Value
                ?? UInt32(index)
            let quartzFrame = CoordinateConverter.appKitToQuartz(
                rect: screen.frame,
                primaryScreenHeight: primaryHeight
            )
            let quartzVisibleFrame = CoordinateConverter.appKitToQuartz(
                rect: screen.visibleFrame,
                primaryScreenHeight: primaryHeight
            )
            return ScreenGeometry(id: screenID, frame: quartzFrame, visibleFrame: quartzVisibleFrame)
        }
    }

    // MARK: - Application Matching

    private func findRunningApplication(for hit: DockAppHit) -> NSRunningApplication? {
        let apps = NSWorkspace.shared.runningApplications.filter { $0.activationPolicy != .prohibited }

        if let hitURL = hit.bundleURL?.standardizedFileURL {
            if let exact = apps.first(where: { $0.bundleURL?.standardizedFileURL == hitURL }) {
                return exact
            }
            let hitResolved = hitURL.resolvingSymlinksInPath()
            if let resolved = apps.first(where: { $0.bundleURL?.resolvingSymlinksInPath() == hitResolved }) {
                return resolved
            }
            let hitName = hitURL.lastPathComponent
            if let byBundleName = apps.first(where: { $0.bundleURL?.lastPathComponent == hitName }) {
                return byBundleName
            }
        }

        if let title = hit.title {
            if let byLocalized = apps.first(where: { $0.localizedName == title }) {
                return byLocalized
            }
            if let byLocalizedCI = apps.first(where: {
                $0.localizedName?.localizedCaseInsensitiveCompare(title) == .orderedSame
            }) {
                return byLocalizedCI
            }
        }

        return nil
    }

    // MARK: - Moving Running Apps

    private func moveRunningApp(
        _ app: NSRunningApplication,
        fallbackURL: URL?,
        to targetScreen: ScreenGeometry,
        screens: [ScreenGeometry],
        scope: WindowMoveScope
    ) {
        let appElement = AXUIElementCreateApplication(app.processIdentifier)

        // Fast path: app is not hidden and already has accessible windows we can move immediately
        // before activating, avoiding visual flicker on the source display.
        if !app.isHidden {
            let candidates = movableWindows(for: appElement)
            let visible = candidates.filter { !isMinimized($0) }
            let toMove = selectWindows(visible: visible, all: candidates, scope: scope)

            if !toMove.isEmpty {
                performWindowMoves(toMove, appElement: appElement, to: targetScreen, screens: screens)
                raiseAndActivate(app: app, primaryWindow: toMove.first)
                return
            }
        }

        // Slow path: app is hidden, on another Space with no immediately reachable windows,
        // or running with zero open windows (e.g. Finder/Safari after closing all windows).
        if app.isHidden {
            app.unhide()
        }
        activateApp(app)

        let hadAnyWindows = !AccessibilityHelper.getElements(appElement, kAXWindowsAttribute).isEmpty
        if !hadAnyWindows, let reopenURL = app.bundleURL ?? fallbackURL {
            let config = NSWorkspace.OpenConfiguration()
            config.activates = true
            NSWorkspace.shared.openApplication(at: reopenURL, configuration: config)
        }

        pollAndMove(
            pid: app.processIdentifier,
            to: targetScreen,
            scope: scope,
            attemptsRemaining: 15,
            interval: 0.1
        )
    }

    private func launchAndMoveApp(at bundleURL: URL, to targetScreen: ScreenGeometry, scope: WindowMoveScope) {
        let config = NSWorkspace.OpenConfiguration()
        config.activates = true

        NSWorkspace.shared.openApplication(at: bundleURL, configuration: config) { [weak self] app, _ in
            guard let app else { return }
            let pid = app.processIdentifier
            Task { @MainActor [weak self] in
                self?.pollAndMove(
                    pid: pid,
                    to: targetScreen,
                    scope: scope,
                    attemptsRemaining: 30,
                    interval: 0.12
                )
            }
        }
    }

    private func pollAndMove(
        pid: pid_t,
        to targetScreen: ScreenGeometry,
        scope: WindowMoveScope,
        attemptsRemaining: Int,
        interval: TimeInterval
    ) {
        guard attemptsRemaining > 0 else { return }
        guard let app = NSRunningApplication(processIdentifier: pid), !app.isTerminated else { return }

        let appElement = AXUIElementCreateApplication(pid)
        let candidates = movableWindows(for: appElement)
        let visible = candidates.filter { !isMinimized($0) }
        let toMove = selectWindows(visible: visible, all: candidates, scope: scope)

        if !toMove.isEmpty {
            let screens = currentScreenGeometries()
            let refreshedTarget = screens.first(where: { $0.id == targetScreen.id }) ?? targetScreen
            performWindowMoves(toMove, appElement: appElement, to: refreshedTarget, screens: screens)
            raiseAndActivate(app: app, primaryWindow: toMove.first)
            return
        }

        DispatchQueue.main.asyncAfter(deadline: .now() + interval) { [weak self] in
            self?.pollAndMove(
                pid: pid,
                to: targetScreen,
                scope: scope,
                attemptsRemaining: attemptsRemaining - 1,
                interval: interval
            )
        }
    }

    // MARK: - Window Selection & Movement

    private func movableWindows(for appElement: AXUIElement) -> [AXUIElement] {
        var ordered: [AXUIElement] = []

        func appendIfUnique(_ candidate: AXUIElement?) {
            guard let candidate else { return }
            if !ordered.contains(where: { CFEqual($0, candidate) }) {
                ordered.append(candidate)
            }
        }

        appendIfUnique(AccessibilityHelper.getElement(appElement, kAXFocusedWindowAttribute))
        appendIfUnique(AccessibilityHelper.getElement(appElement, kAXMainWindowAttribute))
        for window in AccessibilityHelper.getElements(appElement, kAXWindowsAttribute) {
            appendIfUnique(window)
        }

        let standardWindows = ordered.filter { isStandardMovableWindow($0, requireStandardSubrole: true) }
        if !standardWindows.isEmpty {
            return standardWindows
        }
        return ordered.filter { isStandardMovableWindow($0, requireStandardSubrole: false) }
    }

    private func isStandardMovableWindow(_ window: AXUIElement, requireStandardSubrole: Bool) -> Bool {
        if let role = AccessibilityHelper.getString(window, kAXRoleAttribute), role != kAXWindowRole {
            return false
        }
        if AccessibilityHelper.getBool(window, Self.fullScreenAttribute) == true {
            // Native macOS Full Screen windows live on dedicated Spaces and cannot be moved via AX.
            return false
        }
        if requireStandardSubrole {
            let subrole = AccessibilityHelper.getString(window, kAXSubroleAttribute)
            guard subrole == kAXStandardWindowSubrole else {
                return false
            }
        }
        guard let frame = AccessibilityHelper.getFrame(window), frame.width > 1, frame.height > 1 else {
            return false
        }
        return AccessibilityHelper.isAttributeSettable(window, kAXPositionAttribute)
    }

    private func isMinimized(_ window: AXUIElement) -> Bool {
        AccessibilityHelper.getBool(window, kAXMinimizedAttribute) == true
    }

    private func selectWindows(
        visible: [AXUIElement],
        all: [AXUIElement],
        scope: WindowMoveScope
    ) -> [AXUIElement] {
        switch scope {
        case .frontWindowOnly:
            if let firstVisible = visible.first {
                return [firstVisible]
            }
            if let firstAny = all.first {
                return [firstAny]
            }
            return []
        case .allWindows:
            // Move all currently unminimized windows; if every window is minimized, unminimize and move them.
            return visible.isEmpty ? all : visible
        }
    }

    private func performWindowMoves(
        _ windows: [AXUIElement],
        appElement: AXUIElement,
        to targetScreen: ScreenGeometry,
        screens: [ScreenGeometry]
    ) {
        // Temporarily disable AXEnhancedUserInterface (used by Chromium/Electron apps) so
        // cross-display resize + move happens instantaneously without fighting animations.
        let hadEnhancedUI = AccessibilityHelper.getBool(appElement, Self.enhancedUIAttribute) == true
        if hadEnhancedUI {
            AccessibilityHelper.setBool(appElement, Self.enhancedUIAttribute, false)
        }
        defer {
            if hadEnhancedUI {
                AccessibilityHelper.setBool(appElement, Self.enhancedUIAttribute, true)
            }
        }

        // Move back-to-front so the frontmost window finishes on top in Z-order.
        for window in windows.reversed() {
            if isMinimized(window) {
                AccessibilityHelper.setBool(window, kAXMinimizedAttribute, false)
            }
            moveSingleWindow(window, to: targetScreen, screens: screens)
        }
    }

    private func moveSingleWindow(
        _ window: AXUIElement,
        to targetScreen: ScreenGeometry,
        screens: [ScreenGeometry]
    ) {
        guard let currentFrame = AccessibilityHelper.getFrame(window) else { return }
        guard let sourceScreen = WindowGeometry.screen(forWindow: currentFrame, in: screens) else { return }
        guard let desiredFrame = WindowGeometry.targetFrame(
            for: currentFrame,
            from: sourceScreen,
            to: targetScreen
        ) else {
            return
        }

        // 1. Move onto the target display first so macOS updates display constraints/scale factor.
        AccessibilityHelper.setPoint(window, kAXPositionAttribute, desiredFrame.origin)

        // 2. Apply proportional target size if resizable.
        if AccessibilityHelper.isAttributeSettable(window, kAXSizeAttribute),
           desiredFrame.size != currentFrame.size
        {
            AccessibilityHelper.setSize(window, kAXSizeAttribute, desiredFrame.size)
        }

        // 3. Re-read actual size (some apps enforce min/max/fixed dimensions) and clamp origin cleanly.
        let actualSize = AccessibilityHelper.getSize(window, kAXSizeAttribute) ?? desiredFrame.size
        let finalOrigin = WindowGeometry.clampOrigin(
            desiredOrigin: desiredFrame.origin,
            actualSize: actualSize,
            inside: targetScreen.visibleFrame
        )
        AccessibilityHelper.setPoint(window, kAXPositionAttribute, finalOrigin)
    }

    private func raiseAndActivate(app: NSRunningApplication, primaryWindow: AXUIElement?) {
        if let primaryWindow {
            AccessibilityHelper.setBool(primaryWindow, kAXMainAttribute, true)
            AccessibilityHelper.performAction(primaryWindow, kAXRaiseAction)
        }
        activateApp(app)
        if let primaryWindow {
            AccessibilityHelper.performAction(primaryWindow, kAXRaiseAction)
        }
    }

    private func activateApp(_ app: NSRunningApplication) {
        app.activate(options: [.activateIgnoringOtherApps])
    }
}
