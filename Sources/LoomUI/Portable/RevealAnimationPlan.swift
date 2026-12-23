import Foundation

public enum RevealAnimationPlan {
    public static let duration: Double = 0.35
    public static let farControlPoints: (x1: Double, y1: Double, x2: Double, y2: Double) = (0.5, 1.0 + 0.4 / 3.0, 1.0, 1.0)

    public static func nearSpringSpeed(duration: Double, revealDuration: Double = duration) -> Float {
        Float(duration / revealDuration)
    }

    public static func snappedPositionDelta(from p0: CGFloat, to target: CGFloat, scale: CGFloat) -> CGPoint {
        let s = max(1, scale)
        return CGPoint(x: 0, y: (p0 * s).rounded() / s - (-target * s).rounded() / s)
    }

    public static func anchoredScrollOffset(
        rowFrame: CGRect,
        viewport: CGRect,
        insetTop: CGFloat,
        insetBottom: CGFloat,
        currentOffset: CGFloat,
        maxOffset: CGFloat,
        center: CGFloat,
        scale: CGFloat
    ) -> CGFloat {
        let top = viewport.minY + insetTop + rowFrame.height / 2
        let bottom = viewport.maxY - insetBottom - rowFrame.height / 2
        let offset = currentOffset + rowFrame.midY - min(max(top, center), bottom)
        return min(max(0, (offset * scale).rounded() / scale), maxOffset)
    }

    public static func flashDelay(near: Bool, revealDuration: Double = duration) -> Double {
        near ? 0 : revealDuration
    }
}
