import XCTest
import LoomCore
@testable import LoomUI

final class VoiceBlobCurveTests: XCTestCase {
    func testSegmentErrorThresholdsAndLambda() {
        XCTAssertEqual(LoomVoiceBlobCurve.segmentCount(for: 0.5), 2)
        XCTAssertEqual(LoomVoiceBlobCurve.segmentCount(for: 1.0), 3)
        XCTAssertEqual(LoomVoiceBlobCurve.segmentCount(for: 4.0), 4)
        XCTAssertEqual(LoomVoiceBlobCurve.segmentCount(for: 10.0), 6)
        XCTAssertEqual(LoomVoiceBlobCurve.segmentCount(for: 40.0), 8)
        XCTAssertEqual(LoomVoiceBlobCurve.segmentCount(for: 1000.0), 8)

        let expectedLambda = 60 * log(1 / Double(LoomVoiceBlobLevel.decay))
        XCTAssertEqual(LoomVoiceBlobCurve.lambda(), expectedLambda, accuracy: 1e-9)
    }

    func testCurveControlPointsAndGeometricLevels() {
        let curve = LoomVoiceBlobCurve.make(from: 0.2, to: 1.0, settle: 0.8, reach: 10.0)
        XCTAssertEqual(curve.segments, 6)
        XCTAssertEqual(curve.levels.count, 7)
        XCTAssertEqual(curve.levels[0], 0.2, accuracy: 1e-6)
        XCTAssertGreaterThan(curve.levels[6], curve.levels[0])
        XCTAssertLessThan(curve.levels[6], 1.0)

        let a = LoomVoiceBlobCurve.lambda() * 0.8 / 6.0
        let e = exp(-a)
        XCTAssertEqual(curve.controlPoints.c1x, 1.0 / 3, accuracy: 1e-6)
        XCTAssertEqual(curve.controlPoints.c1y, Float(a / (1 - e) / 3), accuracy: 1e-6)
        XCTAssertEqual(curve.controlPoints.c2x, 2.0 / 3, accuracy: 1e-6)
        XCTAssertEqual(curve.controlPoints.c2y, Float(1 - a * e / (1 - e) / 3), accuracy: 1e-6)

        var k: CGFloat = 1
        for level in curve.levels {
            XCTAssertEqual(level, 0.2 * k + 1.0 * (1 - k), accuracy: 1e-6)
            k *= CGFloat(e)
        }
    }
}
