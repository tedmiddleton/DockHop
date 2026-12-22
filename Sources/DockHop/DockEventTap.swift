@preconcurrency import ApplicationServices
import CoreGraphics
import DockHopCore
import Foundation

/// Intercepts configured modifier-clicks (or middle-clicks) on Dock application icons,
/// swallowing both mouse-down and matching mouse-up so macOS doesn't trigger default actions
/// (like revealing in Finder on Cmd-click or hiding the current app on Option-click).
@MainActor
final class DockEventTap {
    private enum SwallowedButton {
        case left
        case middle
    }

    private let settings: SettingsStore
    private let onDockAppClicked: @MainActor (DockAppHit) -> Void

    private var eventTap: CFMachPort?
    private var runLoopSource: CFRunLoopSource?
    private var swallowingButton: SwallowedButton?

    var isRunning: Bool {
        eventTap != nil
    }

    init(
        settings: SettingsStore,
        onDockAppClicked: @escaping @MainActor (DockAppHit) -> Void
    ) {
        self.settings = settings
        self.onDockAppClicked = onDockAppClicked
    }

    @discardableResult
    func start() -> Bool {
        if eventTap != nil {
            return true
        }

        let mask: CGEventMask =
            (1 << CGEventType.leftMouseDown.rawValue)
            | (1 << CGEventType.leftMouseUp.rawValue)
            | (1 << CGEventType.leftMouseDragged.rawValue)
            | (1 << CGEventType.otherMouseDown.rawValue)
            | (1 << CGEventType.otherMouseUp.rawValue)
            | (1 << CGEventType.otherMouseDragged.rawValue)

        let userInfo = Unmanaged.passUnretained(self).toOpaque()

        guard let tap = CGEvent.tapCreate(
            tap: .cgSessionEventTap,
            place: .headInsertEventTap,
            options: .defaultTap,
            eventsOfInterest: mask,
            callback: { _, type, event, userInfo in
                guard let userInfo else {
                    return Unmanaged.passUnretained(event)
                }
                let instance = Unmanaged<DockEventTap>.fromOpaque(userInfo).takeUnretainedValue()
                let shouldSwallow = MainActor.assumeIsolated {
                    instance.shouldSwallowEvent(type: type, event: event)
                }
                return shouldSwallow ? nil : Unmanaged.passUnretained(event)
            },
            userInfo: userInfo
        ) else {
            return false
        }

        let source = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, tap, 0)
        CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
        CGEvent.tapEnable(tap: tap, enable: true)

        eventTap = tap
        runLoopSource = source
        return true
    }

    func stop() {
        swallowingButton = nil
        if let tap = eventTap {
            CGEvent.tapEnable(tap: tap, enable: false)
            CFMachPortInvalidate(tap)
        }
        if let source = runLoopSource {
            CFRunLoopRemoveSource(CFRunLoopGetMain(), source, .commonModes)
        }
        eventTap = nil
        runLoopSource = nil
    }

    /// Returns `true` if the event should be swallowed, `false` to pass it through untouched.
    private func shouldSwallowEvent(type: CGEventType, event: CGEvent) -> Bool {
        if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
            if let tap = eventTap {
                CGEvent.tapEnable(tap: tap, enable: true)
            }
            swallowingButton = nil
            return false
        }

        // Finish swallowing any drag/up events matching a swallowed mouse-down.
        if let swallowed = swallowingButton {
            switch (swallowed, type) {
            case (.left, .leftMouseDragged):
                return true
            case (.left, .leftMouseUp):
                swallowingButton = nil
                return true
            case (.middle, .otherMouseDragged) where event.getIntegerValueField(.mouseEventButtonNumber) == 2:
                return true
            case (.middle, .otherMouseUp) where event.getIntegerValueField(.mouseEventButtonNumber) == 2:
                swallowingButton = nil
                return true
            case (_, .leftMouseDown), (_, .otherMouseDown):
                // Reset stale state if a mouse-up was somehow missed.
                swallowingButton = nil
            default:
                break
            }
        }

        guard settings.isEnabled else {
            return false
        }

        let isMiddleButton: Bool
        switch type {
        case .leftMouseDown:
            isMiddleButton = false
        case .otherMouseDown:
            guard event.getIntegerValueField(.mouseEventButtonNumber) == 2 else {
                return false
            }
            isMiddleButton = true
        default:
            return false
        }

        guard settings.trigger.matches(isMiddleButton: isMiddleButton, flags: event.flags) else {
            return false
        }

        guard let hit = DockInspector.hitTestDockApp(at: event.location) else {
            return false
        }

        swallowingButton = isMiddleButton ? .middle : .left

        let callback = onDockAppClicked
        DispatchQueue.main.async {
            callback(hit)
        }

        return true
    }
}
