import Foundation
import LoomCore

struct LoomGlassWaveMaskLayout: Equatable {
    let frame: CGRect
    let barRect: CGRect
    let barRadius: CGFloat
    let overflowRect: CGRect
    let overflowLocations: [Double]

    init(size: CGSize, spec: LoomGlassWaveSpec) {
        frame = CGRect(origin: .zero, size: size)
        barRect = CGRect(x: 0, y: 0, width: size.width, height: spec.rest)
        barRadius = min(spec.rest, size.width) / 2
        overflowRect = CGRect(x: 0, y: spec.rest, width: size.width, height: max(0, size.height - spec.rest))
        let edge = Double(spec.edgeInset(width: size.width))
        overflowLocations = [0, edge * 0.5, edge, 1 - edge, 1 - edge * 0.5, 1]
    }
}

struct LoomGlassWaveColorFade: Equatable {
    static let duration = 0.3

    var from: [Float]
    var elapsed: Double

    init(from: [Float], elapsed: Double = 0) {
        self.from = from
        self.elapsed = elapsed
    }

    mutating func advance(by seconds: Double) -> Bool {
        elapsed += seconds
        return elapsed < Self.duration
    }

    func interpolate(to target: [Float]) -> [Float] {
        guard from.count == target.count else { return target }
        let k = Float(min(1, elapsed / Self.duration))
        return zip(from, target).map { $0 + ($1 - $0) * k }
    }
}

struct LoomGlassWaveConfigUpdate: Equatable {
    let fresh: Bool
    let changed: Bool
    let resized: Bool

    static func compare(
        hasModel: Bool,
        previous: LoomGlassWaveSpec,
        next: LoomGlassWaveSpec,
        previousDark: Bool,
        dark: Bool
    ) -> LoomGlassWaveConfigUpdate {
        let fresh = !hasModel || next.seed != previous.seed || next.crests != previous.crests
        let changed = fresh || next != previous || dark != previousDark
        let resized = next.rest != previous.rest || next.disc != previous.disc
        return LoomGlassWaveConfigUpdate(fresh: fresh, changed: changed, resized: resized)
    }
}

enum LoomGlassWaveState {
    static func mode(flat: Bool, hasBackdrop: Bool) -> LoomGlassWaveMode {
        flat ? .flat : hasBackdrop ? .glass : .plain
    }

    static func animates(spec: LoomGlassWaveSpec, reducesMotion: Bool, discSettled: Bool?, isActive: Bool) -> Bool {
        guard !spec.flat, !reducesMotion else { return false }
        return discSettled.map { !$0 } ?? (spec.animated && isActive)
    }

    static func frameStep(_ seconds: Double) -> Double {
        seconds > 0 ? min(0.05, seconds) : 1 / 60
    }

    static func wantsFrames(visible: Bool, hasModel: Bool, animates: Bool, hasFade: Bool) -> Bool {
        visible && hasModel && (animates || hasFade)
    }

    static func shouldFadeColor(
        hadPalette: Bool,
        visible: Bool,
        reducesMotion: Bool,
        hasFrameDriver: Bool,
        hasShown: Bool
    ) -> Bool {
        hadPalette && visible && !reducesMotion && hasFrameDriver && hasShown
    }
}
