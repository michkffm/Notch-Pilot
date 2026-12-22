import Foundation
#if canImport(CoreGraphics)
import CoreGraphics
#endif

/// Geometry in global AppKit screen coordinates (points, y increasing upward).
public enum NotchGeometry {
    /// The optional live overlay stays up during running or paused timers only.
    public static func supportsLiveCountdown(_ status: TimeControls.TimerStatus) -> Bool {
        status == .running || status == .paused
    }

    /// The gap between the unobscured top-left and top-right screen areas.
    /// Returns nil rather than estimating a housing on unsupported or inconsistent displays.
    public static func housing(
        screen: CGRect,
        topInset: CGFloat,
        topLeft: CGRect?,
        topRight: CGRect?
    ) -> CGRect? {
        guard valid(screen), topInset.isFinite, topInset > 0, topInset < screen.height,
              let left = topLeft, let right = topRight,
              valid(left), valid(right) else { return nil }

        let bottom = screen.maxY - topInset
        let width = right.minX - left.maxX
        guard bottom < screen.maxY,
              left.minX == screen.minX, right.maxX == screen.maxX,
              left.maxY == screen.maxY, right.maxY == screen.maxY,
              left.minY <= bottom, right.minY <= bottom,
              left.minY >= screen.minY, right.minY >= screen.minY,
              width > 0, width <= screen.width / 2 else { return nil }

        return CGRect(x: left.maxX, y: bottom, width: width, height: topInset)
    }

    /// A compact preview below the measured camera housing, never over the menu bar.
    /// Pass the current visible frame (not a cached one): Dock and menu bar settings can change it.
    public static func compactPreviewFrame(housing: CGRect, visibleFrame: CGRect) -> CGRect? {
        guard valid(housing), valid(visibleFrame) else { return nil }

        let height: CGFloat = 36
        let sidePadding: CGFloat = 10
        let gap: CGFloat = 4
        let top = min(housing.minY, visibleFrame.maxY) - gap
        let frame = CGRect(x: housing.minX - sidePadding, y: top - height,
                           width: housing.width + 2 * sidePadding, height: height)
        guard valid(frame), frame.maxY < housing.minY,
              frame.minX >= visibleFrame.minX, frame.maxX <= visibleFrame.maxX,
              frame.minY >= visibleFrame.minY, frame.maxY <= visibleFrame.maxY else { return nil }
        return frame
    }

    private static func valid(_ rect: CGRect) -> Bool {
        rect.origin.x.isFinite && rect.origin.y.isFinite &&
        rect.size.width.isFinite && rect.size.height.isFinite &&
        rect.size.width > 0 && rect.size.height > 0 &&
        rect.maxX.isFinite && rect.maxY.isFinite
    }
}
