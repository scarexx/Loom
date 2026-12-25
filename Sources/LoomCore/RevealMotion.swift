public enum LoomRevealMotion {
    public static let key = "reveal"
    public static let duration: Double = LoomSlideMotion.stripDuration
    public static let far = LoomTiming.bezier(0.5, 1.0 + 0.4 / 3.0, 1.0, 1.0)
    public static let flashName = "loom.reveal.flash"
    public static let flashOpacity: Double = 0.5

    public static func pulse(from opacity: Double, at elapsed: Double) -> Double? {
        let there = LoomSlideMotion.springDuration
        guard elapsed < 2 * there else { return nil }
        return opacity + (flashOpacity - opacity) * LoomSlideMotion.curve(over: there).progress(at: min(elapsed, 2 * there - elapsed))
    }

    public static func flashDelay(near: Bool) -> Double {
        near ? 0 : duration
    }

    public static func flashOpacity(at elapsed: Double, delay: Double) -> Double? {
        let wait = max(0, delay)
        if elapsed < wait { return 0 }
        return pulse(from: 0, at: elapsed - wait)
    }

    public static func revealProgress(near: Bool, at elapsed: Double) -> Double {
        guard duration > 0, elapsed > 0 else { return 0 }
        guard elapsed < duration else { return 1 }
        if near { return LoomSlideMotion.curve(over: duration).progress(at: elapsed) }
        return LoomTimingCurve(far).value(at: elapsed / duration)
    }
}
