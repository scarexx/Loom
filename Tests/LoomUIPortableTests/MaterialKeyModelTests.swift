import Foundation
@testable import LoomUI
import XCTest

final class MaterialKeyModelTests: XCTestCase {
    func testKeyTransitionsAndWholeViewPolicy() {
        let full: (Int) -> Bool = { LoomMaterialPolicy.isFull($0, menuRaw: 5, selectionRaw: 4) }
        let base = LoomMaterialKey(material: LoomMaterialPolicy.appearanceBasedRaw, dark: false, reduced: false)
        XCTAssertFalse(base.keepsWholeView(isFull: full))

        let inactive = base.with(inactive: true)
        XCTAssertTrue(inactive.inactive)
        XCTAssertTrue(inactive.keepsWholeView(isFull: full))

        let behind = LoomMaterialKey(material: LoomMaterialPolicy.appearanceBasedRaw, dark: true, reduced: false, behindWindow: true)
        XCTAssertTrue(behind.keepsWholeView(isFull: full))
        XCTAssertFalse(behind.withinWindow.behindWindow)
        XCTAssertTrue(behind.withinWindow.dark)

        XCTAssertTrue(LoomMaterialKey(material: LoomMaterialPolicy.lightRaw, dark: false, reduced: false).keepsWholeView(isFull: full))
        XCTAssertTrue(LoomMaterialKey(material: LoomMaterialPolicy.darkRaw, dark: true, reduced: false).keepsWholeView(isFull: full))
        XCTAssertTrue(LoomMaterialKey(material: LoomMaterialPolicy.ultraDarkRaw, dark: true, reduced: false).keepsWholeView(isFull: full))
        XCTAssertTrue(LoomMaterialKey(material: 5, dark: false, reduced: false).keepsWholeView(isFull: full))
        XCTAssertTrue(LoomMaterialKey(material: 4, dark: false, reduced: false).keepsWholeView(isFull: full))
        XCTAssertFalse(LoomMaterialKey(material: 6, dark: false, reduced: false).keepsWholeView(isFull: full))
    }

    func testMaterialNameMappingCoversAllSupportedNames() {
        XCTAssertEqual(LoomMaterialPolicy.materialName("window"), .window)
        XCTAssertEqual(LoomMaterialPolicy.materialName("light"), .light)
        XCTAssertEqual(LoomMaterialPolicy.materialName("ultraDark"), .ultraDark)
        XCTAssertEqual(LoomMaterialPolicy.materialName("dark"), .dark)
        XCTAssertEqual(LoomMaterialPolicy.materialName("hudWindow"), .hudWindow)
        XCTAssertEqual(LoomMaterialPolicy.materialName("titlebar"), .titlebar)
        XCTAssertEqual(LoomMaterialPolicy.materialName("menu"), .menu)
        XCTAssertEqual(LoomMaterialPolicy.materialName("popover"), .popover)
        XCTAssertEqual(LoomMaterialPolicy.materialName("selection"), .selection)
        XCTAssertNil(LoomMaterialPolicy.materialName("unknown"))
    }

    func testCacheAndMissingEvictionAtLimit() {
        var cache: [Int: String] = [:]
        for i in 0..<16 {
            LoomMaterialPolicy.store("v\(i)", for: i, in: &cache)
        }
        XCTAssertEqual(cache.count, 16)
        LoomMaterialPolicy.store("v16", for: 16, in: &cache)
        XCTAssertEqual(cache.count, 1)
        XCTAssertEqual(cache[16], "v16")

        var missing: Set<Int> = []
        for i in 0..<16 {
            LoomMaterialPolicy.recordMissing(i, in: &missing)
        }
        XCTAssertEqual(missing.count, 16)
        LoomMaterialPolicy.recordMissing(16, in: &missing)
        XCTAssertEqual(missing, [16])
    }
}
