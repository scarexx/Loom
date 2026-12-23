import XCTest
import LoomCore
@testable import LoomUI

final class OverlayEffectRegistryTests: XCTestCase {
    private final class Token {}

    func testLimitsAndCenteredFrameAndDefaults() {
        XCTAssertEqual(LoomOverlayRegistry<Int>.limit(for: .app), 64)
        XCTAssertEqual(LoomOverlayRegistry<Int>.limit(for: .user), 8)
        XCTAssertEqual(LoomOverlayRegistry<Int>.limit(for: .untrusted), 8)
        XCTAssertEqual(LoomOverlayRegistry<Int>.defaultPlayDuration, 3)
        XCTAssertEqual(LoomOverlayRegistry<Int>.defaultFlyDuration, 0.2)
        XCTAssertEqual(
            LoomOverlayRegistry<Int>.centeredFrame(center: CGPoint(x: 50, y: 80), size: CGSize(width: 20, height: 30)),
            CGRect(x: 40, y: 65, width: 20, height: 30)
        )
    }

    func testLifecycleInsertRemoveDrainAndCapacity() {
        let registry = LoomOverlayRegistry<String>()
        XCTAssertTrue(registry.isEmpty)
        XCTAssertEqual(registry.count, 0)
        XCTAssertTrue(registry.canAdd(limit: 2))

        let a = ObjectIdentifier(Token())
        let b = ObjectIdentifier(Token())
        let c = ObjectIdentifier(Token())
        registry.insert("alpha", for: a)
        registry.insert("beta", for: b)
        XCTAssertFalse(registry.isEmpty)
        XCTAssertEqual(registry.count, 2)
        XCTAssertFalse(registry.canAdd(limit: 2))
        XCTAssertTrue(registry.canAdd(limit: 3))

        XCTAssertEqual(registry.remove(a), "alpha")
        XCTAssertNil(registry.remove(a))
        XCTAssertEqual(registry.count, 1)
        XCTAssertTrue(registry.canAdd(limit: 2))

        registry.insert("gamma", for: c)
        let drained = Set(registry.drain())
        XCTAssertEqual(drained, ["beta", "gamma"])
        XCTAssertTrue(registry.isEmpty)
        XCTAssertEqual(registry.count, 0)
    }
}
