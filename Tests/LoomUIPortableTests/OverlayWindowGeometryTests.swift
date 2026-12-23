import Foundation
@testable import LoomUI
import XCTest

final class OverlayWindowGeometryTests: XCTestCase {
    func testSpanningProducesIntegralUnion() {
        XCTAssertTrue(OverlayWindowGeometry.spanning([]).isNull)
        XCTAssertEqual(
            OverlayWindowGeometry.spanning([
                CGRect(x: 1.4, y: 2.8, width: 10.2, height: 20.1),
                CGRect(x: -0.3, y: 5.0, width: 5.0, height: 30.2)
            ]),
            CGRect(x: -1, y: 2, width: 13, height: 34)
        )
    }

    func testCommonScreenUsesMidpointContainment() {
        let primary = CGRect(x: 0, y: 0, width: 1440, height: 900)
        let secondary = CGRect(x: 1440, y: 0, width: 1920, height: 1080)
        XCTAssertNil(OverlayWindowGeometry.commonScreen([], screens: [primary, secondary]))
        XCTAssertEqual(
            OverlayWindowGeometry.commonScreen([
                CGRect(x: 100, y: 100, width: 200, height: 100),
                CGRect(x: 1390, y: 200, width: 80, height: 40)
            ], screens: [primary, secondary]),
            primary
        )
        XCTAssertEqual(
            OverlayWindowGeometry.commonScreen([
                CGRect(x: 1500, y: 100, width: 100, height: 100)
            ], screens: [primary, secondary]),
            secondary
        )
        XCTAssertNil(
            OverlayWindowGeometry.commonScreen([
                CGRect(x: 100, y: 100, width: 50, height: 50),
                CGRect(x: 1600, y: 100, width: 50, height: 50)
            ], screens: [primary, secondary])
        )
    }

    func testScreenFrameInsetsAndClampsToCommonScreen() {
        let screen = CGRect(x: 0, y: 0, width: 1000, height: 800)
        XCTAssertEqual(
            OverlayWindowGeometry.screenFrame(spanning: [CGRect(x: 10, y: 20, width: 100, height: 80)], margin: 30, screens: [screen]),
            CGRect(x: 0, y: 0, width: 140, height: 130)
        )
        XCTAssertNil(OverlayWindowGeometry.screenFrame(spanning: [], margin: 10, screens: [screen]))
    }

    func testBorrowedAnchorIndexResolvesPreviousSibling() {
        XCTAssertNil(OverlayWindowGeometry.borrowedAnchorIndex(for: nil))
        XCTAssertNil(OverlayWindowGeometry.borrowedAnchorIndex(for: 0))
        XCTAssertEqual(OverlayWindowGeometry.borrowedAnchorIndex(for: 1), 0)
        XCTAssertEqual(OverlayWindowGeometry.borrowedAnchorIndex(for: 4), 3)
    }
}
