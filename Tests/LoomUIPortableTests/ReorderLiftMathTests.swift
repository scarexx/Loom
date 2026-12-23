import Foundation
import LoomCore
@testable import LoomUI
import XCTest

final class ReorderLiftMathTests: XCTestCase {
    func testDisplacementAndShiftedOrigin() {
        let offset = ReorderLiftMath.displacement(from: CGPoint(x: 30, y: 55), to: CGPoint(x: 12, y: 70))
        XCTAssertEqual(offset, CGPoint(x: 18, y: -15))
        XCTAssertEqual(ReorderLiftMath.shiftedOrigin(CGPoint(x: 40, y: 10), by: offset), CGPoint(x: 22, y: 25))
    }

    func testSlideCurveChoosesStripForHold() {
        let strip = ReorderLiftMath.slideCurve(hold: true)
        XCTAssertEqual(strip, .strip)
        XCTAssertEqual(strip.duration, 0.2)
        XCTAssertEqual(strip.timingName, "easeOut")

        let row = ReorderLiftMath.slideCurve(hold: false)
        XCTAssertEqual(row, .row)
        XCTAssertEqual(row.duration, 0.25)
        XCTAssertEqual(row.timingName, "default")
    }

    func testNonReorderableControlFilter() {
        XCTAssertTrue(ReorderLiftMath.isNonReorderableControl(.toggle))
        XCTAssertTrue(ReorderLiftMath.isNonReorderableControl(.slider))
        XCTAssertTrue(ReorderLiftMath.isNonReorderableControl(.stepSlider))
        XCTAssertTrue(ReorderLiftMath.isNonReorderableControl(.textField))
        XCTAssertFalse(ReorderLiftMath.isNonReorderableControl(.button))
        XCTAssertFalse(ReorderLiftMath.isNonReorderableControl(.text))
        XCTAssertFalse(ReorderLiftMath.isNonReorderableControl(.vstack))
    }

    func testUnionSlotRect() {
        XCTAssertNil(ReorderLiftMath.unionSlotRect([]))
        XCTAssertEqual(ReorderLiftMath.unionSlotRect([CGRect(x: 10, y: 20, width: 30, height: 40)]), CGRect(x: 10, y: 20, width: 30, height: 40))
        XCTAssertEqual(
            ReorderLiftMath.unionSlotRect([
                CGRect(x: 10, y: 20, width: 30, height: 40),
                CGRect(x: 25, y: 5, width: 50, height: 30)
            ]),
            CGRect(x: 10, y: 5, width: 65, height: 55)
        )
    }
}
