import Foundation
import LoomCore
import LoomGeometry
import XCTest
@testable import LoomCompiler
@testable import LoomUI

final class PortableWave2UIFixesTests: XCTestCase {
    func testTextPieceRangeRejectsIntMinWithoutTrapping() {
        XCTAssertNil(TextPieceRange(.list([.int(.min), .int(3)])))
        XCTAssertNil(TextPieceRange(.list([.int(1), .int(.min)])))
        XCTAssertNil(TextPieceRange(.list([.int(.max), .int(3)])))
        XCTAssertNotNil(TextPieceRange(.list([.int(-TextPieceRange.limit), .int(TextPieceRange.limit)])))
    }

    func testVectorGradientSpreadClampsExtremeTinyPeriods() throws {
        for end in ["1e-18", "-1e-18"] {
            let svg = """
            <svg viewBox='0 0 1024 1024'>
              <linearGradient id='g' gradientUnits='userSpaceOnUse' x1='0' x2='\(end)' spreadMethod='repeat'>
                <stop offset='0' stop-color='red'/><stop offset='1' stop-color='white'/>
              </linearGradient>
              <rect x='600' width='100' height='100' fill='url(#g)'/>
            </svg>
            """
            let document = try LoomCompiler.compile("Svg(\"\"\"\(svg)\"\"\")", trust: .untrusted)
            let spread = try XCTUnwrap(VectorGradientSpread(document.vectors[0].content.gradients[0], covering: CGRect(x: 600, y: 0, width: 100, height: 100)))
            XCTAssertEqual(spread.offsets.count, 2, end)
        }
    }

    func testEntranceTracksHonorExplicitFadeSideDuration() {
        let own = LoomCurve(kind: .timing("easeIn"), duration: 0.7, delay: 0.1)
        for name in ["fade", "opacity"] {
            for animation in [0.25, 1.0] {
                let tracks = LoomEntranceTrack.tracks(LoomTransition("\(name)/0.5").enter, duration: 0.5, curve: nil, animation: animation, outside: 0)
                XCTAssertEqual(tracks.map(\.motion), [.timed(0.5, .side)], "\(name)/0.5 @ \(animation)")
            }
            let withOwner = LoomEntranceTrack.tracks(LoomTransition("\(name)/0.5").enter, duration: 0.5, curve: own, animation: 0.25, outside: 0)
            XCTAssertEqual(withOwner.map(\.motion), [.timed(0.5, .side)], "\(name)/0.5 with owner")
            let plain = LoomEntranceTrack.tracks(LoomTransition(name).enter, duration: 0.4, curve: own, animation: 0.25, outside: 0)
            XCTAssertEqual(plain.map(\.motion), [.curve(own)], name)
        }
    }
}
