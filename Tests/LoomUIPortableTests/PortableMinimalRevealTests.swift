#if LOOM_PORTABLE
import Foundation
import LoomCompiler
import LoomCore
@testable import LoomNavigation
@testable import LoomUI
import XCTest

final class PortableMinimalRevealTests: XCTestCase {
    private func rows(_ count: Int, _ changed: [Int: Double] = [:]) -> Value {
        let heights: [Int: Double] = [1: 52, 7: 50, 8: 48, 249: 60, 250: 52]
        return .list((0..<count).map { .record(["id": .int($0), "height": .double(changed[$0] ?? heights[$0] ?? 40)]) })
    }

    private func list(_ count: Int = 400) throws -> (LoomView, Element) {
        let source = """
        state items = []
        state other = 0
        ScrollView {
            List(spacing: 0) {
                for item in items key item.id {
                    Rect().fill("#3366cc").frame(height: item.height).fillWidth().id("r\\(item.id)")
                }
            }
        }
        """
        let view = LoomView(document: try LoomCompiler.compile(source), context: LoomUIContext(theme: .light, localize: { $0 }), initialState: ["items": rows(count)],
                            frame: CGRect(x: 0, y: 0, width: 400, height: 300), trust: .app)
        return (view, try XCTUnwrap(view.firstScroll()))
    }

    private func settle(_ view: LoomView, line: UInt = #line) {
        for _ in 0..<4 {
            let turn = expectation(description: "turn")
            DispatchQueue.main.async { turn.fulfill() }
            wait(for: [turn], timeout: 20)
        }
        XCTAssertFalse(view.pendingRevealScheduled, line: line)
    }

    private func reveal(_ id: String, _ edge: String, _ previous: String? = nil, in view: LoomView, line: UInt = #line) {
        view.revealMinimalWhenReady(id: id, edge: edge, previous: previous)
        settle(view, line: line)
        XCTAssertNil(view.pendingReveal, line: line)
    }

    func testARevealWaitsForItsRowWhileTheListStays() throws {
        let (view, scroll) = try list(40)
        view.updateNow()
        view.revealMinimalWhenReady(id: "r250", edge: "bottom")
        view.updateNow()
        XCTAssertEqual(view.pendingReveal?.id, "r250")
        settle(view)
        view.runtime.set("other", .int(1))
        view.updateNow()
        XCTAssertEqual(view.pendingReveal?.id, "r250")
        view.scroll(scroll, toOffset: 900, animated: false)
        view.updateNow()
        settle(view)
        XCTAssertEqual(view.pendingReveal?.id, "r250")
        XCTAssertEqual(scroll.scrollOffset.y, 900)
        view.runtime.set("items", rows(400))
        view.updateNow()
        settle(view)
        XCTAssertNil(view.pendingReveal)
        XCTAssertEqual(view.rect(of: try XCTUnwrap(view.element(id: "r250"))).maxY, view.rect(of: scroll).maxY)
    }

    func testARevealExpiresWhenTheRowsChangeWithoutItsRow() throws {
        let (view, scroll) = try list(40)
        var ended = 0
        view.revealMinimalWhenReady(id: "r250", edge: "bottom") { ended += 1 }
        settle(view)
        XCTAssertEqual(ended, 0)
        view.runtime.set("items", rows(40, [1: 60]))
        view.updateNow()
        XCTAssertNil(view.pendingReveal)
        XCTAssertEqual(ended, 1)
        view.runtime.set("items", rows(400))
        view.updateNow()
        settle(view)
        XCTAssertEqual(scroll.scrollOffset.y, 0)
    }

    func testARevealPutsItsRowAtTheEdgeItCameFrom() throws {
        let (view, scroll) = try list()
        for (start, id, edge, previous, offset) in [
            (30, "r8", "top", nil, 342), (400, "r8", "bottom", nil, 90), (0, "r8", "top", "r7", 292), (400, "r8", "bottom", "r9", 130),
            (0, "r8", "top", "r250", 290), (70, "r5", "top", nil, 70), (70, "r5", "bottom", nil, 70), (9000, "r0", "bottom", nil, 0)
        ] as [(CGFloat, String, String, String?, CGFloat)] {
            view.scroll(scroll, toOffset: start, animated: false)
            view.updateNow()
            reveal(id, edge, previous, in: view)
            XCTAssertEqual(scroll.scrollOffset.y, offset, "\(id) \(edge) \(previous ?? "")")
        }
        reveal("r399", "bottom", in: view)
        XCTAssertEqual(scroll.scrollOffset.y, scroll.maxScrollOffset)
    }

    func testARowFarAwayIsBuiltAndMeetsTheEdge() throws {
        for (edge, previous) in [("top", nil), ("bottom", nil), ("top", "r249")] as [(String, String?)] {
            let (view, scroll) = try list()
            XCTAssertNil(view.element(id: "r250"))
            reveal("r250", edge, previous, in: view)
            let row = view.rect(of: try XCTUnwrap(view.element(id: "r250"))), viewport = view.rect(of: scroll)
            XCTAssertEqual(edge == "top" ? row.minY - viewport.minY : viewport.maxY - row.maxY, previous == nil ? 0 : 60, "\(edge) \(previous ?? "")")
            XCTAssertTrue((view.surface as? LoomPlainSurface)?.session.keptElements.isEmpty == true)
        }
    }

    func testARevealPutsItsRowInTheMiddle() throws {
        let (view, scroll) = try list()
        for (id, offset) in [("r20", 700), ("r19", 660), ("r0", 0), ("r2", 0)] as [(String, CGFloat)] {
            XCTAssertTrue(view.reveal(id: id))
            XCTAssertEqual(scroll.scrollOffset.y, offset, id)
        }
        view.revealWhenReady(id: "r6")
        settle(view)
        XCTAssertNil(view.pendingReveal)
        XCTAssertEqual(scroll.scrollOffset.y, 122)
        for id in ["r250", "r40", "r249"] {
            XCTAssertNil(view.element(id: id))
            XCTAssertTrue(view.reveal(id: id))
            XCTAssertEqual(view.rect(of: try XCTUnwrap(view.element(id: id))).midY, view.rect(of: scroll).midY, accuracy: 0.5, id)
        }
        XCTAssertTrue(view.reveal(id: "r399"))
        XCTAssertEqual(scroll.scrollOffset.y, scroll.maxScrollOffset)
        XCTAssertFalse(view.reveal(id: "missing"))
        XCTAssertTrue((view.surface as? LoomPlainSurface)?.session.keptElements.isEmpty == true)
    }

    func testTheScrollOfARevealIsToldFromTheScrollOfTheUser() throws {
        let (view, scroll) = try list()
        var heard: [String] = []
        view.onScroll = { [weak view] _ in heard.append(view?.isPlacingMinimalReveal == true ? "reveal" : "user") }
        view.advanceScrolling()
        view.revealMinimalWhenReady(id: "r20", edge: "bottom") { heard.append("placed") }
        settle(view)
        XCTAssertEqual(heard, ["reveal", "placed"])
        view.scrollByUser(scroll, by: 40)
        view.advanceScrolling()
        XCTAssertEqual(heard, ["reveal", "placed", "user"])
    }

    func testAReleasedViewEndsItsReveal() throws {
        for waits in [false, true] {
            var ended = 0
            weak var released: LoomView?
            do {
                let (view, _) = try list(40)
                view.revealMinimalWhenReady(id: "r250", edge: "bottom") { ended += 1 }
                if waits { settle(view) }
                XCTAssertEqual(ended, 0)
                released = view
            }
            XCTAssertNil(released)
            XCTAssertEqual(ended, 1)
        }
    }

    func testAnotherScrollOrDocumentEndsAWaitingReveal() throws {
        let (view, scroll) = try list(40)
        let other = try LoomCompiler.compile("Rect()"), context = LoomUIContext(theme: .light, localize: { $0 })
        for (name, end) in [("user", { view.scrollByUser(scroll, by: 40) }), ("wheel", { view.userScrolled() }), ("reveal", { _ = view.reveal(id: "r3") }),
                            ("document", { view.update(context: context, document: other) })] as [(String, () -> Void)] {
            var ended = 0
            view.revealMinimalWhenReady(id: "r250", edge: "bottom") { ended += 1 }
            settle(view)
            XCTAssertEqual(ended, 0, name)
            end()
            XCTAssertNil(view.pendingReveal, name)
            XCTAssertEqual(ended, 1, name)
        }
    }

    private final class SpyMeasurer: TextMeasurer {
        func measureText(_ element: Element, maxWidth: CGFloat) -> CGSize { .zero }
        func imageSize(_ element: Element) -> CGSize { .zero }
    }

    private final class RevealSpySurface: LoomViewSurface {
        struct ScrollEvent: Equatable {
            let from: CGFloat
            let to: CGFloat
            let near: Bool
        }

        struct FlashEvent: Equatable {
            let rowId: String
            let hasScroll: Bool
            let delay: Double
        }

        let session: LoomLayoutSession
        var inputCaptureHint: String?
        var liveOffset: CGFloat = 0
        var scrolls: [ScrollEvent] = []
        var flashes: [FlashEvent] = []
        var cancels: [Bool] = []

        init(_ request: LoomViewSurfaceRequest) {
            session = LoomLayoutSession(document: request.document, state: request.state, measurer: SpyMeasurer(), environment: request.environment,
                                        libraries: request.context.libraries, trust: request.trust)
        }

        func wear(_ theme: LoomTheme) {}
        func revealOffset(of scroll: Element) -> CGFloat { liveOffset }
        func revealScroll(_ scroll: Element, from startOffset: CGFloat, to targetOffset: CGFloat, near: Bool) {
            scrolls.append(ScrollEvent(from: startOffset, to: targetOffset, near: near))
        }
        func flashReveal(_ row: Element, in scroll: Element?, color: LoomColor, delay: Double) {
            flashes.append(FlashEvent(rowId: row.style.id, hasScroll: scroll != nil, delay: delay))
        }
        func cancelReveal(of scroll: Element, keepMotion: Bool) {
            cancels.append(keepMotion)
        }
    }

    func testRevealAndMinimalRevealAnimateGlideFlashAndHonorFlags() throws {
        defer { LoomView.makeSurface = nil }
        LoomView.makeSurface = { RevealSpySurface($0) }
        let (view, scroll) = try list(80)
        let spy = try XCTUnwrap(view.surface as? RevealSpySurface)

        XCTAssertTrue(view.reveal(id: "r6", animated: true, flash: true))
        XCTAssertEqual(spy.scrolls.last, .init(from: 0, to: 122, near: true))
        XCTAssertEqual(spy.flashes.last, .init(rowId: "r6", hasScroll: true, delay: 0))

        spy.scrolls.removeAll()
        spy.flashes.removeAll()
        XCTAssertTrue(view.reveal(id: "r6", animated: true, flash: true))
        XCTAssertTrue(spy.scrolls.isEmpty)
        XCTAssertEqual(spy.flashes, [.init(rowId: "r6", hasScroll: true, delay: 0)])

        spy.scrolls.removeAll()
        spy.flashes.removeAll()
        XCTAssertTrue(view.reveal(id: "r40", animated: true, flash: true))
        let farTarget = scroll.scrollOffset.y
        XCTAssertEqual(spy.scrolls, [.init(from: farTarget - 300, to: farTarget, near: false)])
        XCTAssertEqual(spy.flashes, [.init(rowId: "r40", hasScroll: true, delay: LoomRevealMotion.duration)])

        spy.scrolls.removeAll()
        spy.flashes.removeAll()
        XCTAssertTrue(view.reveal(id: "r5", animated: false, flash: true))
        XCTAssertTrue(spy.scrolls.isEmpty)
        XCTAssertEqual(spy.flashes, [.init(rowId: "r5", hasScroll: true, delay: 0)])

        spy.scrolls.removeAll()
        spy.flashes.removeAll()
        XCTAssertTrue(view.reveal(id: "r12", animated: true, flash: false))
        XCTAssertEqual(spy.scrolls.count, 1)
        XCTAssertTrue(spy.flashes.isEmpty)

        spy.scrolls.removeAll()
        spy.liveOffset = -40
        XCTAssertEqual(view.visualScrollOffset(of: scroll).y, scroll.scrollOffset.y - 40)
        XCTAssertEqual(view.animatedScrollOffset(of: scroll), scroll.scrollOffset.y - 40)
        let expectedStart = scroll.scrollOffset.y - 40
        XCTAssertTrue(view.reveal(id: "r10", animated: true, flash: false))
        XCTAssertEqual(spy.scrolls.last?.from, expectedStart)
        XCTAssertEqual(spy.scrolls.last?.near, true)

        spy.cancels.removeAll()
        view.scrollByUser(scroll, by: 20)
        XCTAssertTrue(spy.cancels.contains(false))

        spy.scrolls.removeAll()
        spy.flashes.removeAll()
        spy.liveOffset = 0
        view.scroll(scroll, toOffset: 30, animated: false)
        view.updateNow()
        reveal("r8", "top", nil, in: view)
        XCTAssertEqual(spy.scrolls.count, 1)
        XCTAssertEqual(spy.scrolls[0].to, 342)
        XCTAssertTrue(spy.flashes.isEmpty)

        let plain = LoomView(
            document: try LoomCompiler.compile("VStack { Rect().frame(width: 80, height: 24).id(\"solo\") }"),
            context: LoomUIContext(theme: .light, localize: { $0 }),
            frame: CGRect(x: 0, y: 0, width: 100, height: 60),
            trust: .app
        )
        let plainSpy = try XCTUnwrap(plain.surface as? RevealSpySurface)
        XCTAssertTrue(plain.reveal(id: "solo", animated: true, flash: true))
        XCTAssertEqual(plainSpy.flashes, [.init(rowId: "solo", hasScroll: false, delay: 0)])
        plainSpy.flashes.removeAll()
        XCTAssertTrue(plain.reveal(id: "solo", animated: true, flash: false))
        XCTAssertTrue(plainSpy.flashes.isEmpty)
    }
}
#endif
