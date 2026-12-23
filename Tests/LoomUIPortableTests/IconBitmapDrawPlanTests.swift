import XCTest
import LoomGeometry
@testable import LoomUI

final class IconBitmapDrawPlanTests: XCTestCase {
    func testResolveAction() {
        XCTAssertEqual(LoomIconBitmapDrawPlan.resolveAction(rect: CGRect(x: 0, y: 0, width: 0, height: 16), hasFill: false, isMask: false), .skip)
        XCTAssertEqual(LoomIconBitmapDrawPlan.resolveAction(rect: CGRect(x: 0, y: 0, width: 16, height: -1), hasFill: true, isMask: true), .skip)
        XCTAssertEqual(LoomIconBitmapDrawPlan.resolveAction(rect: CGRect(x: 0, y: 0, width: 16, height: 16), hasFill: false, isMask: false), .drawImage)
        XCTAssertEqual(LoomIconBitmapDrawPlan.resolveAction(rect: CGRect(x: 0, y: 0, width: 16, height: 16), hasFill: false, isMask: true), .drawImage)
        XCTAssertEqual(LoomIconBitmapDrawPlan.resolveAction(rect: CGRect(x: 0, y: 0, width: 16, height: 16), hasFill: true, isMask: true), .paintMask)
        XCTAssertEqual(LoomIconBitmapDrawPlan.resolveAction(rect: CGRect(x: 0, y: 0, width: 16, height: 16), hasFill: true, isMask: false), .paintSourceIn)
    }

    func testMaskAndUnflippedTransformsAndDeviceMatrix() {
        let mask = LoomIconBitmapDrawPlan.maskTransform(pixelWidth: 48, pixelHeight: 32, size: CGSize(width: 24, height: 16))
        XCTAssertEqual(CGPoint(x: 0, y: 0).applying(mask), CGPoint(x: 0, y: 32))
        XCTAssertEqual(CGPoint(x: 24, y: 16).applying(mask), CGPoint(x: 48, y: 0))
        XCTAssertEqual(CGPoint(x: 6, y: 4).applying(mask), CGPoint(x: 12, y: 24))

        let rect = CGRect(x: 10, y: 20, width: 30, height: 40)
        XCTAssertEqual(LoomIconBitmapDrawPlan.unflippedTranslationY(for: rect), 80)
        let unflipped = LoomIconBitmapDrawPlan.unflippedTransform(for: rect)
        XCTAssertEqual(CGPoint(x: 10, y: 20).applying(unflipped), CGPoint(x: 10, y: 60))
        XCTAssertEqual(CGPoint(x: 40, y: 60).applying(unflipped), CGPoint(x: 40, y: 20))

        let device = LoomIconBitmapDrawPlan.DeviceMatrix(a: 2, b: 0.5, c: -0.5, d: 2).transform
        XCTAssertEqual(device, CGAffineTransform(a: 2, b: 0.5, c: -0.5, d: 2, tx: 0, ty: 0))
    }
}
