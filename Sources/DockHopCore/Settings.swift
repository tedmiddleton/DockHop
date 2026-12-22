import CoreGraphics
import Foundation

/// The mouse + modifier trigger used to invoke DockHop when clicking a Dock app icon.
public enum DockTrigger: String, CaseIterable, Codable, Sendable {
    case commandClick = "commandClick"
    case optionClick = "optionClick"
    case controlOptionClick = "controlOptionClick"
    case middleClick = "middleClick"

    public var displayName: String {
        switch self {
        case .commandClick:
            return "⌘ Cmd + Click"
        case .optionClick:
            return "⌥ Option + Click"
        case .controlOptionClick:
            return "⌃⌥ Control + Option + Click"
        case .middleClick:
            return "Middle Click"
        }
    }

    public var shortDescription: String {
        switch self {
        case .commandClick:
            return "Cmd + Click"
        case .optionClick:
            return "Option + Click"
        case .controlOptionClick:
            return "Control + Option + Click"
        case .middleClick:
            return "Middle Click"
        }
    }

    /// Modifier flags that must match (ignoring Caps Lock, Fn, numeric pad, etc.).
    public var requiredModifiers: CGEventFlags {
        switch self {
        case .commandClick:
            return [.maskCommand]
        case .optionClick:
            return [.maskAlternate]
        case .controlOptionClick:
            return [.maskControl, .maskAlternate]
        case .middleClick:
            return []
        }
    }

    /// Whether this trigger responds to a left mouse button or middle mouse button.
    public var usesMiddleButton: Bool {
        self == .middleClick
    }

    /// The modifier mask checked when matching click events.
    public static let relevantModifierMask: CGEventFlags = [
        .maskCommand,
        .maskAlternate,
        .maskControl,
        .maskShift
    ]

    /// Evaluates whether a mouse event matches this trigger.
    /// - Parameters:
    ///   - isMiddleButton: `true` for middle button (`otherMouseDown` with button number 2), `false` for primary left button.
    ///   - flags: Raw `CGEventFlags` from the event.
    public func matches(isMiddleButton: Bool, flags: CGEventFlags) -> Bool {
        guard isMiddleButton == usesMiddleButton else {
            return false
        }
        let activeModifiers = flags.intersection(Self.relevantModifierMask)
        return activeModifiers == requiredModifiers
    }
}

/// Which windows of the clicked application should be moved to the Dock's monitor.
public enum WindowMoveScope: String, CaseIterable, Codable, Sendable {
    case frontWindowOnly = "frontWindowOnly"
    case allWindows = "allWindows"

    public var displayName: String {
        switch self {
        case .frontWindowOnly:
            return "Front Window Only"
        case .allWindows:
            return "All Windows"
        }
    }
}

/// Persistent user preferences for DockHop.
public final class SettingsStore: @unchecked Sendable {
    public enum Keys {
        public static let isEnabled = "dockhop.isEnabled"
        public static let trigger = "dockhop.trigger"
        public static let windowScope = "dockhop.windowScope"
    }

    private let defaults: UserDefaults
    private let lock = NSLock()

    public var onChange: (@Sendable () -> Void)?

    public init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    public var isEnabled: Bool {
        get {
            lock.withLock {
                if defaults.object(forKey: Keys.isEnabled) == nil {
                    return true
                }
                return defaults.bool(forKey: Keys.isEnabled)
            }
        }
        set {
            lock.withLock {
                defaults.set(newValue, forKey: Keys.isEnabled)
            }
            onChange?()
        }
    }

    public var trigger: DockTrigger {
        get {
            lock.withLock {
                guard
                    let raw = defaults.string(forKey: Keys.trigger),
                    let value = DockTrigger(rawValue: raw)
                else {
                    return .commandClick
                }
                return value
            }
        }
        set {
            lock.withLock {
                defaults.set(newValue.rawValue, forKey: Keys.trigger)
            }
            onChange?()
        }
    }

    public var windowScope: WindowMoveScope {
        get {
            lock.withLock {
                guard
                    let raw = defaults.string(forKey: Keys.windowScope),
                    let value = WindowMoveScope(rawValue: raw)
                else {
                    return .frontWindowOnly
                }
                return value
            }
        }
        set {
            lock.withLock {
                defaults.set(newValue.rawValue, forKey: Keys.windowScope)
            }
            onChange?()
        }
    }
}
