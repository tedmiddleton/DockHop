import CoreGraphics
import Foundation

/// A display's geometry represented in Quartz / Accessibility global coordinates
/// (origin at top-left of the primary display, +Y pointing downward).
public struct ScreenGeometry: Equatable, Sendable {
    public let id: UInt32
    /// Full display bounds in Quartz coordinates.
    public let frame: CGRect
    /// Usable area excluding menu bar and Dock, in Quartz coordinates.
    public let visibleFrame: CGRect

    public init(id: UInt32, frame: CGRect, visibleFrame: CGRect) {
        self.id = id
        self.frame = frame
        self.visibleFrame = visibleFrame
    }
}

/// Pure coordinate conversion helpers between AppKit (bottom-left primary origin, +Y up)
/// and Quartz / Accessibility (top-left primary origin, +Y down).
public enum CoordinateConverter {
    /// Converts an AppKit rectangle into Quartz/AX global coordinates.
    /// - Parameters:
    ///   - appKitRect: Rect in `NSScreen` coordinate space.
    ///   - primaryScreenHeight: Height of the primary display (the screen with `frame.origin == .zero`).
    public static func appKitToQuartz(rect appKitRect: CGRect, primaryScreenHeight: CGFloat) -> CGRect {
        let quartzY = primaryScreenHeight - (appKitRect.origin.y + appKitRect.size.height)
        return CGRect(
            x: appKitRect.origin.x,
            y: quartzY,
            width: appKitRect.size.width,
            height: appKitRect.size.height
        )
    }

    /// Converts a Quartz/AX point into AppKit global coordinates.
    public static func quartzToAppKit(point quartzPoint: CGPoint, primaryScreenHeight: CGFloat) -> CGPoint {
        CGPoint(x: quartzPoint.x, y: primaryScreenHeight - quartzPoint.y)
    }

    /// Converts a Quartz/AX rectangle into AppKit global coordinates.
    public static func quartzToAppKit(rect quartzRect: CGRect, primaryScreenHeight: CGFloat) -> CGRect {
        let appKitY = primaryScreenHeight - (quartzRect.origin.y + quartzRect.size.height)
        return CGRect(
            x: quartzRect.origin.x,
            y: appKitY,
            width: quartzRect.size.width,
            height: quartzRect.size.height
        )
    }
}
