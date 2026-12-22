@preconcurrency import ApplicationServices
import AppKit
import CoreGraphics
import Foundation

/// Information extracted when a click lands on a Dock application icon.
struct DockAppHit: Sendable {
    let title: String?
    let bundleURL: URL?
    let isRunning: Bool
    /// Click coordinates in Quartz global coordinates (top-left primary origin, +Y down).
    let clickLocation: CGPoint
}

/// Identifies whether a global Quartz coordinate lands on an application icon in the macOS Dock.
enum DockInspector {
    private static let dockBundleIdentifier = "com.apple.dock"
    private static let axTimeoutSeconds: Float = 0.08
    private static let dockWindowPadding: CGFloat = 140
    private static let dockItemTolerance: CGFloat = 10

    /// Returns a `DockAppHit` if `point` (Quartz coordinates) hits a visible Dock application icon,
    /// or `nil` if the click is anywhere else (normal apps, Dock folders/trash, hidden Dock, etc.).
    static func hitTestDockApp(at point: CGPoint) -> DockAppHit? {
        guard let dockApp = NSRunningApplication.runningApplications(withBundleIdentifier: dockBundleIdentifier).first else {
            return nil
        }
        let dockPID = dockApp.processIdentifier

        // Fast pre-check via WindowServer bounds so clicks inside normal apps (like Cmd+Click
        // on links in a browser or symbols in an editor) return immediately without AX IPC.
        if !isPointNearDockWindow(point, dockPID: dockPID) {
            return nil
        }

        let dockElement = AXUIElementCreateApplication(dockPID)
        AXUIElementSetMessagingTimeout(dockElement, axTimeoutSeconds)

        var rawHit: AXUIElement?
        let status = AXUIElementCopyElementAtPosition(dockElement, Float(point.x), Float(point.y), &rawHit)
        guard status == .success, let hit = rawHit else {
            return nil
        }

        guard let dockItem = findApplicationDockItem(startingAt: hit) else {
            return nil
        }

        // Verify the Dock item's actual visible bounds contain the click point so an auto-hidden
        // or offscreen Dock never hijacks clicks near screen edges.
        if let itemFrame = AccessibilityHelper.getFrame(dockItem) {
            guard itemFrame.insetBy(dx: -dockItemTolerance, dy: -dockItemTolerance).contains(point) else {
                return nil
            }
        }

        // Confirm another higher-level window (e.g., Spotlight, menu dropdown, notification) isn't
        // covering the Dock icon at this exact location.
        let systemWide = AXUIElementCreateSystemWide()
        AXUIElementSetMessagingTimeout(systemWide, axTimeoutSeconds)
        var topRaw: AXUIElement?
        if AXUIElementCopyElementAtPosition(systemWide, Float(point.x), Float(point.y), &topRaw) == .success,
           let topElement = topRaw,
           let topPID = AccessibilityHelper.pid(of: topElement),
           topPID != dockPID
        {
            return nil
        }

        let title = AccessibilityHelper.getString(dockItem, kAXTitleAttribute)
        let bundleURL = AccessibilityHelper.getURL(dockItem, kAXURLAttribute)
        let isRunning = AccessibilityHelper.getBool(dockItem, "AXIsApplicationRunning") ?? false

        guard title != nil || bundleURL != nil else {
            return nil
        }

        return DockAppHit(
            title: title,
            bundleURL: bundleURL,
            isRunning: isRunning,
            clickLocation: point
        )
    }

    private static func findApplicationDockItem(startingAt element: AXUIElement) -> AXUIElement? {
        var current: AXUIElement? = element
        for _ in 0..<4 {
            guard let candidate = current else { break }
            let subrole = AccessibilityHelper.getString(candidate, kAXSubroleAttribute)
            if subrole == "AXApplicationDockItem" {
                return candidate
            }
            current = AccessibilityHelper.getElement(candidate, kAXParentAttribute)
        }
        return nil
    }

    /// Checks whether `point` is near an on-screen Dock bar window.
    /// If no layer-20 Dock window is reported (e.g., OS layout changes), returns `true` to
    /// gracefully fall back to direct Dock AX hit-testing.
    private static func isPointNearDockWindow(_ point: CGPoint, dockPID: pid_t) -> Bool {
        guard let windowInfoList = CGWindowListCopyWindowInfo(
            [.optionOnScreenOnly, .excludeDesktopElements],
            kCGNullWindowID
        ) as? [[String: Any]] else {
            return true
        }

        let dockLayer = Int(CGWindowLevelForKey(.dockWindow))
        var foundDockBarWindow = false

        for info in windowInfoList {
            guard
                let ownerPID = info[kCGWindowOwnerPID as String] as? pid_t,
                ownerPID == dockPID,
                let layer = info[kCGWindowLayer as String] as? Int,
                layer == dockLayer,
                let boundsDict = info[kCGWindowBounds as String] as? NSDictionary,
                let bounds = CGRect(dictionaryRepresentation: boundsDict),
                bounds.width > 10,
                bounds.height > 10
            else {
                continue
            }

            foundDockBarWindow = true
            if bounds.insetBy(dx: -dockWindowPadding, dy: -dockWindowPadding).contains(point) {
                return true
            }
        }

        return !foundDockBarWindow
    }
}
