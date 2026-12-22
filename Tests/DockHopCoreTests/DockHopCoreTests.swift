import CoreGraphics
import Foundation
import Testing
@testable import DockHopCore

@Suite("Coordinate Conversion")
struct CoordinateConverterTests {
    @Test("Primary display AppKit rect converts to Quartz origin (0, 0)")
    func primaryDisplayConversion() {
        let appKitFrame = CGRect(x: 0, y: 0, width: 1920, height: 1080)
        let quartz = CoordinateConverter.appKitToQuartz(rect: appKitFrame, primaryScreenHeight: 1080)
        #expect(quartz == CGRect(x: 0, y: 0, width: 1920, height: 1080))

        // Menu bar (25pt top) + Dock (70pt bottom) -> AppKit visibleFrame y=70, height=985
        let appKitVisible = CGRect(x: 0, y: 70, width: 1920, height: 985)
        let quartzVisible = CoordinateConverter.appKitToQuartz(rect: appKitVisible, primaryScreenHeight: 1080)
        #expect(quartzVisible == CGRect(x: 0, y: 25, width: 1920, height: 985))
    }

    @Test("Secondary display top-aligned right of primary converts accurately")
    func secondaryDisplayRightTaller() {
        // Primary is 1920x1080. Secondary is 2560x1440 to the right, top-aligned with primary.
        // In AppKit, top of primary is y=1080, so secondary y spans -360..1080.
        let appKitSecondary = CGRect(x: 1920, y: -360, width: 2560, height: 1440)
        let quartz = CoordinateConverter.appKitToQuartz(rect: appKitSecondary, primaryScreenHeight: 1080)
        #expect(quartz == CGRect(x: 1920, y: 0, width: 2560, height: 1440))
    }

    @Test("Secondary display above primary converts to negative Quartz Y")
    func secondaryDisplayAbove() {
        let appKitAbove = CGRect(x: 0, y: 1080, width: 1920, height: 1080)
        let quartz = CoordinateConverter.appKitToQuartz(rect: appKitAbove, primaryScreenHeight: 1080)
        #expect(quartz == CGRect(x: 0, y: -1080, width: 1920, height: 1080))
    }

    @Test("Round-trip Quartz <-> AppKit rect conversion is lossless")
    func roundTripRect() {
        let original = CGRect(x: -1440, y: 120, width: 900, height: 600)
        let quartz = CoordinateConverter.appKitToQuartz(rect: original, primaryScreenHeight: 982)
        let back = CoordinateConverter.quartzToAppKit(rect: quartz, primaryScreenHeight: 982)
        #expect(back == original)
    }
}

@Suite("Window Geometry")
struct WindowGeometryTests {
    let laptop = ScreenGeometry(
        id: 1,
        frame: CGRect(x: 0, y: 0, width: 1500, height: 1000),
        visibleFrame: CGRect(x: 0, y: 40, width: 1500, height: 900)
    )

    let external = ScreenGeometry(
        id: 2,
        frame: CGRect(x: 1500, y: 0, width: 3000, height: 1600),
        visibleFrame: CGRect(x: 1500, y: 25, width: 3000, height: 1500)
    )

    @Test("Point lookup handles interior, bottom-edge boundary, and nearest fallback")
    func screenContainingPoint() {
        let screens = [laptop, external]

        // Interior of external display
        #expect(WindowGeometry.screen(containing: CGPoint(x: 2200, y: 1550), in: screens)?.id == 2)
        // Exact bottom boundary of laptop display (y == maxY)
        #expect(WindowGeometry.screen(containing: CGPoint(x: 500, y: 1000), in: screens)?.id == 1)
        // Slightly outside right edge falls back to external
        #expect(WindowGeometry.screen(containing: CGPoint(x: 4520, y: 800), in: screens)?.id == 2)
    }

    @Test("Window ownership picks display with largest overlap area")
    func screenForWindowLargestOverlap() {
        let screens = [laptop, external]
        // Straddles boundary x=1500: 200px on laptop, 800px on external
        let straddling = CGRect(x: 1300, y: 200, width: 1000, height: 600)
        #expect(WindowGeometry.screen(forWindow: straddling, in: screens)?.id == 2)
    }

    @Test("Preserves relative position and size moving from large monitor to laptop")
    func preservesRelativePositionAndSize() {
        // Right half of external visibleFrame (1500x1500 starting at x=3000, y=25)
        let rightHalfOnExternal = CGRect(x: 3000, y: 25, width: 1500, height: 1500)
        let moved = WindowGeometry.targetFrame(for: rightHalfOnExternal, from: external, to: laptop)

        // Should become right half of laptop visibleFrame (750x900 starting at x=750, y=40)
        #expect(moved == CGRect(x: 750, y: 40, width: 750, height: 900))
    }

    @Test("Centered 50% window remains centered 50% when moving to larger monitor")
    func centeredWindowScalesProportionally() {
        // Centered 50% width x 50% height on laptop visibleFrame (0, 40, 1500, 900)
        let centered = CGRect(x: 375, y: 265, width: 750, height: 450)
        let moved = WindowGeometry.targetFrame(for: centered, from: laptop, to: external)

        // Centered 50% on external visibleFrame (1500, 25, 3000, 1500) -> (2250, 400, 1500, 750)
        #expect(moved == CGRect(x: 2250, y: 400, width: 1500, height: 750))
    }

    @Test("Already visible window on target monitor returns nil to avoid unnecessary movement")
    func alreadyOnTargetMonitor() {
        let onLaptop = CGRect(x: 100, y: 100, width: 600, height: 500)
        let moved = WindowGeometry.targetFrame(for: onLaptop, from: laptop, to: laptop)
        #expect(moved == nil)
    }

    @Test("Mostly off-screen window on target monitor is clamped back into visible bounds")
    func offscreenSameMonitorIsRescued() {
        let mostlyOffscreen = CGRect(x: 1450, y: 920, width: 600, height: 400)
        let moved = WindowGeometry.targetFrame(for: mostlyOffscreen, from: laptop, to: laptop)
        #expect(moved == CGRect(x: 900, y: 540, width: 600, height: 400))
    }

    @Test("Post-resize origin clamping keeps non-resizable window inside target monitor")
    func postResizeOriginClamping() {
        // Desired origin was near right edge assuming width=400, but app enforced min width=900
        let clamped = WindowGeometry.clampOrigin(
            desiredOrigin: CGPoint(x: 1100, y: 600),
            actualSize: CGSize(width: 900, height: 500),
            inside: laptop.visibleFrame
        )
        #expect(clamped == CGPoint(x: 600, y: 440))
    }
}

@Suite("Trigger Matching & Settings")
struct TriggerAndSettingsTests {
    @Test("Command + Click matches only Cmd + primary button")
    func commandClickMatching() {
        let trigger = DockTrigger.commandClick
        #expect(trigger.matches(isMiddleButton: false, flags: [.maskCommand]))
        // Caps Lock / secondaryFn should not interfere
        #expect(trigger.matches(isMiddleButton: false, flags: [.maskCommand, .maskAlphaShift, .maskSecondaryFn]))
        // Extra Shift or Option should not match
        #expect(!trigger.matches(isMiddleButton: false, flags: [.maskCommand, .maskShift]))
        #expect(!trigger.matches(isMiddleButton: false, flags: [.maskCommand, .maskAlternate]))
        // Middle button should not match
        #expect(!trigger.matches(isMiddleButton: true, flags: [.maskCommand]))
    }

    @Test("Option + Click and Control + Option + Click match exact modifiers")
    func optionAndControlOptionMatching() {
        #expect(DockTrigger.optionClick.matches(isMiddleButton: false, flags: [.maskAlternate]))
        #expect(!DockTrigger.optionClick.matches(isMiddleButton: false, flags: [.maskControl, .maskAlternate]))

        #expect(DockTrigger.controlOptionClick.matches(isMiddleButton: false, flags: [.maskControl, .maskAlternate]))
        #expect(!DockTrigger.controlOptionClick.matches(isMiddleButton: false, flags: [.maskAlternate]))
    }

    @Test("Middle Click matches middle button without modifiers")
    func middleClickMatching() {
        let trigger = DockTrigger.middleClick
        #expect(trigger.matches(isMiddleButton: true, flags: []))
        #expect(trigger.matches(isMiddleButton: true, flags: [.maskAlphaShift]))
        #expect(!trigger.matches(isMiddleButton: true, flags: [.maskCommand]))
        #expect(!trigger.matches(isMiddleButton: false, flags: []))
    }

    @Test("SettingsStore uses requested defaults and persists updates")
    func settingsDefaultsAndPersistence() {
        let suiteName = "com.dockhop.tests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let store = SettingsStore(defaults: defaults)
        #expect(store.isEnabled == true)
        #expect(store.trigger == .commandClick)
        #expect(store.windowScope == .frontWindowOnly)

        store.isEnabled = false
        store.trigger = .controlOptionClick
        store.windowScope = .allWindows

        let reloaded = SettingsStore(defaults: defaults)
        #expect(reloaded.isEnabled == false)
        #expect(reloaded.trigger == .controlOptionClick)
        #expect(reloaded.windowScope == .allWindows)
    }
}
