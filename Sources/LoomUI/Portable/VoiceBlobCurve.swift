import Foundation
import LoomCore

struct LoomVoiceBlobCurve: Equatable {
    struct ControlPoints: Equatable {
        let c1x: Float
        let c1y: Float
        let c2x: Float
        let c2y: Float
    }

    static let segmentError: [(Int, CGFloat)] = [(2, 0.082), (3, 0.026), (4, 0.0104), (6, 0.0027), (8, 0.001)]
    static let errorTolerance: CGFloat = 0.05
    static let maxSegments = 8

    let segments: Int
    let controlPoints: ControlPoints
    let levels: [CGFloat]

    static func lambda(decay: CGFloat = LoomVoiceBlobLevel.decay) -> Double {
        60 * log(1 / Double(decay))
    }

    static func segmentCount(for reach: CGFloat) -> Int {
        segmentError.first { $0.1 * reach < errorTolerance }?.0 ?? maxSegments
    }

    static func make(
        from value: CGFloat,
        to target: CGFloat,
        settle: Double,
        reach: CGFloat,
        decay: CGFloat = LoomVoiceBlobLevel.decay
    ) -> LoomVoiceBlobCurve {
        let segments = segmentCount(for: reach)
        let a = lambda(decay: decay) * settle / Double(segments)
        let e = exp(-a)
        let controlPoints = ControlPoints(
            c1x: 1.0 / 3,
            c1y: Float(a / (1 - e) / 3),
            c2x: 2.0 / 3,
            c2y: Float(1 - a * e / (1 - e) / 3)
        )
        var levels: [CGFloat] = []
        levels.reserveCapacity(segments + 1)
        var k: CGFloat = 1
        for _ in 0 ... segments {
            levels.append(value * k + target * (1 - k))
            k *= CGFloat(e)
        }
        return LoomVoiceBlobCurve(segments: segments, controlPoints: controlPoints, levels: levels)
    }
}
