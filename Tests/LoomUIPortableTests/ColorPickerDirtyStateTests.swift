import Foundation
@testable import LoomUI
import XCTest

final class ColorPickerDirtyStateTests: XCTestCase {
    func testHexToHSVMatchesStandardSRGBConversion() throws {
        let red = try XCTUnwrap(LoomHSV(hex: "#ff0000"))
        XCTAssertEqual(red.hue, 0, accuracy: 0.0001)
        XCTAssertEqual(red.saturation, 1, accuracy: 0.0001)
        XCTAssertEqual(red.brightness, 1, accuracy: 0.0001)

        let telegramBlue = try XCTUnwrap(LoomHSV(hex: "#2481cc"))
        XCTAssertEqual(telegramBlue.hex, "#2481cc")
        XCTAssertEqual(telegramBlue.brightness, 204.0 / 255.0, accuracy: 0.0001)

        let gray = try XCTUnwrap(LoomHSV(hex: "#808080"))
        XCTAssertEqual(gray.hue, 0)
        XCTAssertEqual(gray.saturation, 0)
        XCTAssertEqual(gray.brightness, 128.0 / 255.0, accuracy: 0.0001)

        let magenta = try XCTUnwrap(LoomHSV(hex: "#ff0080"))
        XCTAssertEqual(magenta.hex, "#ff0080")
        XCTAssertGreaterThan(magenta.hue, 0.8)

        let green = try XCTUnwrap(LoomHSV(hex: "#00ff80"))
        XCTAssertEqual(green.hex, "#00ff80")

        XCTAssertNil(LoomHSV(hex: "#123"))
    }

    func testDirtyDiffFlagsOnlyAffectedLayers() {
        let base = LoomHSV(hue: 0.2, saturation: 0.5, brightness: 0.8)
        XCTAssertEqual(ColorPickerDirty.diff(from: base, to: base), [])
        XCTAssertEqual(ColorPickerDirty.diff(from: base, to: LoomHSV(hue: 0.2, saturation: 0.5, brightness: 0.4)), [.plane, .knob])
        XCTAssertEqual(ColorPickerDirty.diff(from: base, to: LoomHSV(hue: 0.6, saturation: 0.5, brightness: 0.8)), [.bar, .knob])
        XCTAssertEqual(ColorPickerDirty.diff(from: base, to: LoomHSV(hue: 0.2, saturation: 0.9, brightness: 0.8)), [.bar, .knob])
        XCTAssertEqual(ColorPickerDirty.diff(from: base, to: LoomHSV(hue: 0.6, saturation: 0.9, brightness: 0.4)), .all)
    }

    func testDrawKeyInvalidatesOnSizeScaleOrSpaceChange() {
        let base = ColorPickerDrawKey(size: CGSize(width: 200, height: 100), scale: 2, space: "sRGB")
        XCTAssertTrue(base.invalidates(nil))
        XCTAssertFalse(base.invalidates(base))
        XCTAssertTrue(base.invalidates(ColorPickerDrawKey(size: CGSize(width: 201, height: 100), scale: 2, space: "sRGB")))
        XCTAssertTrue(base.invalidates(ColorPickerDrawKey(size: CGSize(width: 200, height: 100), scale: 1, space: "sRGB")))
        XCTAssertTrue(base.invalidates(ColorPickerDrawKey(size: CGSize(width: 200, height: 100), scale: 2, space: "p3")))
    }
}
