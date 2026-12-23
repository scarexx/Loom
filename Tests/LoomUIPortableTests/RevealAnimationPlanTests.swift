import Foundation
@testable import LoomUI
import XCTest

final class RevealAnimationPlanTests: XCTestCase {
    func testFarCurveConstantsAndNearSpringSpeed() {
        XCTAssertEqual(RevealAnimationPlan.duration, 0.35)
        XCTAssertEqual(RevealAnimationPlan.farControlPoints.x1, 0.5)
        XCTAssertEqual(RevealAnimationPlan.farControlPoints.y1, 1.0 + 0.4 / 3.0, accuracy: 0.000001)
        XCTAssertEqual(RevealAnimationPlan.farControlPoints.x2, 1.0)
        XCTAssertEqual(RevealAnimationPlan.farControlPoints.y2, 1.0)
        XCTAssertEqual(RevealAnimationPlan.nearSpringSpeed(duration: 0.7), 2.0, accuracy: 0.00001)
    }

    func testSnappedPositionDeltaAlignsToScalePixels() {
        let delta = RevealAnimationPlan.snappedPositionDelta(from: -100.2, to: 140.3, scale: 2)
        XCTAssertEqual(delta.x, 0)
        XCTAssertEqual(delta.y, 40.5, accuracy: 0.0001)

        let minScale = RevealAnimationPlan.snappedPositionDelta(from: -10.4, to: 10.6, scale: 0)
        XCTAssertEqual(minScale.y, 1, accuracy: 0.0001)
    }

    func testAnchoredScrollOffsetClampsCenterAndBounds() {
        let offset = RevealAnimationPlan.anchoredScrollOffset(
            rowFrame: CGRect(x: 0, y: 120, width: 300, height: 40),
            viewport: CGRect(x: 0, y: 0, width: 300, height: 200),
            insetTop: 20,
            insetBottom: 10,
            currentOffset: 50,
            maxOffset: 500,
            center: 100,
            scale: 2
        )
        XCTAssertEqual(offset, 90, accuracy: 0.0001)

        let clampedTop = RevealAnimationPlan.anchoredScrollOffset(
            rowFrame: CGRect(x: 0, y: 100, width: 300, height: 40),
            viewport: CGRect(x: 0, y: 0, width: 300, height: 200),
            insetTop: 20,
            insetBottom: 10,
            currentOffset: 0,
            maxOffset: 500,
            center: 0,
            scale: 2
        )
        XCTAssertEqual(clampedTop, 80, accuracy: 0.0001)

        let clampedMax = RevealAnimationPlan.anchoredScrollOffset(
            rowFrame: CGRect(x: 0, y: 800, width: 300, height: 40),
            viewport: CGRect(x: 0, y: 0, width: 300, height: 200),
            insetTop: 0,
            insetBottom: 0,
            currentOffset: 400,
            maxOffset: 500,
            center: 100,
            scale: 1
        )
        XCTAssertEqual(clampedMax, 500)
    }

    func testFlashDelayWaitsOnlyForFarReveals() {
        XCTAssertEqual(RevealAnimationPlan.flashDelay(near: true), 0)
        XCTAssertEqual(RevealAnimationPlan.flashDelay(near: false), 0.35)
        XCTAssertEqual(RevealAnimationPlan.flashDelay(near: false, revealDuration: 0.5), 0.5)
    }
}
