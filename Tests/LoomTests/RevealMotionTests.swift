import Foundation
import LoomCompiler
import LoomCore
import LoomGeometry
import XCTest

final class RevealMotionTests: XCTestCase {
    func testFlashDelayAndOpacityFollowRevealSpringAndWaitForFarGlide() throws {
        XCTAssertEqual(LoomRevealMotion.flashDelay(near: true), 0)
        XCTAssertEqual(LoomRevealMotion.flashDelay(near: false), LoomRevealMotion.duration)

        XCTAssertEqual(LoomRevealMotion.flashOpacity(at: -0.5, delay: 0), 0)
        XCTAssertEqual(LoomRevealMotion.flashOpacity(at: 0, delay: 0), 0)
        XCTAssertEqual(try XCTUnwrap(LoomRevealMotion.flashOpacity(at: 0.5, delay: 0)), LoomRevealMotion.flashOpacity, accuracy: 1e-4)
        XCTAssertEqual(try XCTUnwrap(LoomRevealMotion.flashOpacity(at: 0.25, delay: 0)), try XCTUnwrap(LoomRevealMotion.pulse(from: 0, at: 0.25)), accuracy: 1e-9)
        XCTAssertNil(LoomRevealMotion.flashOpacity(at: 1.0, delay: 0))

        let delay = LoomRevealMotion.flashDelay(near: false)
        XCTAssertEqual(LoomRevealMotion.flashOpacity(at: 0, delay: delay), 0)
        XCTAssertEqual(LoomRevealMotion.flashOpacity(at: delay / 2, delay: delay), 0)
        XCTAssertEqual(LoomRevealMotion.flashOpacity(at: delay, delay: delay), 0)
        XCTAssertEqual(try XCTUnwrap(LoomRevealMotion.flashOpacity(at: delay + 0.5, delay: delay)), LoomRevealMotion.flashOpacity, accuracy: 1e-4)
        XCTAssertNil(LoomRevealMotion.flashOpacity(at: delay + 1.0, delay: delay))
    }

    func testRevealProgressMatchesNearSpringAndFarBezierBounds() {
        let duration = LoomRevealMotion.duration
        for near in [true, false] {
            XCTAssertEqual(LoomRevealMotion.revealProgress(near: near, at: -0.1), 0)
            XCTAssertEqual(LoomRevealMotion.revealProgress(near: near, at: 0), 0)
            XCTAssertEqual(LoomRevealMotion.revealProgress(near: near, at: duration), 1)
            XCTAssertEqual(LoomRevealMotion.revealProgress(near: near, at: duration + 1), 1)
            let quarter = LoomRevealMotion.revealProgress(near: near, at: duration * 0.25)
            let half = LoomRevealMotion.revealProgress(near: near, at: duration * 0.5)
            let threeQuarters = LoomRevealMotion.revealProgress(near: near, at: duration * 0.75)
            XCTAssertGreaterThan(quarter, 0)
            XCTAssertGreaterThan(half, quarter)
            XCTAssertGreaterThan(threeQuarters, half)
            XCTAssertLessThan(threeQuarters, 1)
        }
        XCTAssertEqual(
            LoomRevealMotion.revealProgress(near: true, at: duration * 0.5),
            LoomSlideMotion.curve(over: duration).progress(at: duration * 0.5),
            accuracy: 1e-9
        )
        XCTAssertEqual(
            LoomRevealMotion.revealProgress(near: false, at: duration * 0.5),
            LoomTimingCurve(LoomRevealMotion.far).value(at: 0.5),
            accuracy: 1e-9
        )
    }

    func testRevealFlashGeometryLivesInLoomCoreAndFindsCardScrollOrRoot() throws {
        let runtime = LoomRuntime(document: try LoomCompiler.compile("""
        ScrollView {
            VStack {
                Rect().id("row")
                Divider()
            }.cornerRadius(6).clip()
        }
        """))
        let scroll = try XCTUnwrap(runtime.root)
        let card = try XCTUnwrap(scroll.children.first)
        let row = try XCTUnwrap(card.children.first)
        scroll.scrollOffset.y = 12
        XCTAssertTrue(LoomRevealFlashGeometry.scrollAncestor(row) === scroll)
        XCTAssertTrue(LoomRevealFlashGeometry.revealCard(row, below: scroll) === card)
        let (host, frame) = LoomRevealFlashGeometry.placement(
            row: row, scroll: scroll, boundsWidth: 100, content: "root",
            absoluteFrame: {
                if $0 === scroll { return CGRect(x: 0, y: 10, width: 90, height: 100) }
                if $0 === card { return CGRect(x: 4, y: 20, width: 82, height: 40) }
                if $0 === row { return CGRect(x: 8, y: 28, width: 74, height: 16) }
                return CGRect(x: 8, y: 44, width: 74, height: 1)
            },
            cardHost: { _ in "card" }, scrollHost: { _ in "scroll" }
        )
        XCTAssertEqual(host, "card")
        XCTAssertEqual(frame, CGRect(x: 0, y: 8, width: 82, height: 17))
    }
}
