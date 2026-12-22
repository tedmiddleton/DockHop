import CoreGraphics
import Foundation

/// Pure geometry calculations for finding screens and mapping window frames
/// across monitors while preserving relative position and size.
public enum WindowGeometry {
    /// Finds the screen containing a Quartz global point, falling back to the nearest screen.
    public static func screen(containing point: CGPoint, in screens: [ScreenGeometry]) -> ScreenGeometry? {
        if let exact = screens.first(where: { $0.frame.contains(point) }) {
            return exact
        }
        // Handle boundary pixels (e.g., y == maxY at the bottom edge of a display).
        let expandedMatches = screens.filter { screen in
            point.x >= screen.frame.minX && point.x <= screen.frame.maxX
                && point.y >= screen.frame.minY && point.y <= screen.frame.maxY
        }
        if let boundary = expandedMatches.first {
            return boundary
        }
        return screens.min { lhs, rhs in
            squaredDistance(from: point, to: lhs.frame) < squaredDistance(from: point, to: rhs.frame)
        }
    }

    /// Finds the screen that best owns a given window frame (in Quartz coordinates),
    /// using largest intersection area, falling back to the screen nearest the window center.
    public static func screen(forWindow windowFrame: CGRect, in screens: [ScreenGeometry]) -> ScreenGeometry? {
        var bestScreen: ScreenGeometry?
        var bestArea: CGFloat = 0

        for screen in screens {
            let intersection = windowFrame.intersection(screen.frame)
            if !intersection.isNull {
                let area = intersection.width * intersection.height
                if area > bestArea {
                    bestArea = area
                    bestScreen = screen
                }
            }
        }

        if let bestScreen {
            return bestScreen
        }

        let center = CGPoint(x: windowFrame.midX, y: windowFrame.midY)
        return screen(containing: center, in: screens)
    }

    /// Computes the target frame for moving a window from `sourceScreen` to `targetScreen`,
    /// preserving relative position and relative size within the visible frame, and clamping
    /// cleanly inside `targetScreen.visibleFrame`.
    ///
    /// Returns `nil` if the window is already on `targetScreen` and reasonably visible
    /// (so DockHop won't unexpectedly shift windows that are already on the clicked monitor).
    public static func targetFrame(
        for windowFrame: CGRect,
        from sourceScreen: ScreenGeometry,
        to targetScreen: ScreenGeometry
    ) -> CGRect? {
        let dst = targetScreen.visibleFrame
        guard dst.width > 0, dst.height > 0 else {
            return nil
        }

        if sourceScreen.id == targetScreen.id {
            // Already on the target monitor: only clamp if the window is mostly off-screen.
            let visibleIntersection = windowFrame.intersection(dst)
            let windowArea = max(windowFrame.width * windowFrame.height, 1)
            let visibleArea = visibleIntersection.isNull ? 0 : (visibleIntersection.width * visibleIntersection.height)
            if visibleArea / windowArea >= 0.2 {
                return nil
            }
            return clamp(frame: windowFrame, inside: dst)
        }

        let src = sourceScreen.visibleFrame
        guard src.width > 0, src.height > 0 else {
            return clamp(frame: windowFrame, inside: dst)
        }

        let relX = (windowFrame.minX - src.minX) / src.width
        let relY = (windowFrame.minY - src.minY) / src.height
        let relW = windowFrame.width / src.width
        let relH = windowFrame.height / src.height

        let newWidth = min(max(round(relW * dst.width), 1), dst.width)
        let newHeight = min(max(round(relH * dst.height), 1), dst.height)

        let rawX = dst.minX + round(relX * dst.width)
        let rawY = dst.minY + round(relY * dst.height)

        let proposed = CGRect(x: rawX, y: rawY, width: newWidth, height: newHeight)
        return clamp(frame: proposed, inside: dst)
    }

    /// Clamps a window origin (and optionally shrinks size if larger than bounds) so it stays
    /// within `bounds`. Useful both for initial placement and post-resize adjustment when an app
    /// enforces its own minimum/maximum window size.
    public static func clamp(frame: CGRect, inside bounds: CGRect) -> CGRect {
        let clampedWidth = min(frame.width, bounds.width)
        let clampedHeight = min(frame.height, bounds.height)

        let maxOriginX = bounds.maxX - clampedWidth
        let maxOriginY = bounds.maxY - clampedHeight

        let clampedX = min(max(frame.origin.x, bounds.minX), maxOriginX)
        let clampedY = min(max(frame.origin.y, bounds.minY), maxOriginY)

        return CGRect(
            x: round(clampedX),
            y: round(clampedY),
            width: round(clampedWidth),
            height: round(clampedHeight)
        )
    }

    /// Clamps only a window's origin using its actual size (e.g., after the target app enforces
    /// a fixed or minimum size) so its top-left stays reachable inside `bounds`.
    public static func clampOrigin(
        desiredOrigin: CGPoint,
        actualSize: CGSize,
        inside bounds: CGRect
    ) -> CGPoint {
        let maxOriginX = max(bounds.minX, bounds.maxX - actualSize.width)
        let maxOriginY = max(bounds.minY, bounds.maxY - actualSize.height)

        let x = min(max(desiredOrigin.x, bounds.minX), maxOriginX)
        let y = min(max(desiredOrigin.y, bounds.minY), maxOriginY)
        return CGPoint(x: round(x), y: round(y))
    }

    private static func squaredDistance(from point: CGPoint, to rect: CGRect) -> CGFloat {
        let dx: CGFloat
        if point.x < rect.minX {
            dx = rect.minX - point.x
        } else if point.x > rect.maxX {
            dx = point.x - rect.maxX
        } else {
            dx = 0
        }

        let dy: CGFloat
        if point.y < rect.minY {
            dy = rect.minY - point.y
        } else if point.y > rect.maxY {
            dy = point.y - rect.maxY
        } else {
            dy = 0
        }

        return dx * dx + dy * dy
    }
}
