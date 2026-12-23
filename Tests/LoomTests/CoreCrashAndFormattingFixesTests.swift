import Foundation
import XCTest
@testable import LoomCompiler
@testable import LoomCore

final class CoreCrashAndFormattingFixesTests: XCTestCase {
    private final class PathRecorder: LoomPathSink {
        var commands: [String] = []
        var endPoints: [CGPoint] = []

        func pathMove(_ point: CGPoint) {
            commands.append("M")
            endPoints.append(point)
        }

        func pathLine(_ point: CGPoint) {
            commands.append("L")
            endPoints.append(point)
        }

        func pathCurve(_ point: CGPoint, control1: CGPoint, control2: CGPoint) {
            commands.append("C")
            endPoints.append(point)
        }

        func pathQuad(_ point: CGPoint, control: CGPoint) {
            commands.append("Q")
            endPoints.append(point)
        }

        func pathClose() {
            commands.append("Z")
        }
    }

    private func grows(_ old: String, _ new: String) -> Bool {
        LoomCounterText.isNondecreasing(
            from: LoomCounterText.segments(old, count: old),
            to: LoomCounterText.segments(new, count: new)
        )
    }

    func testEmojiWithSkinToneEnforcesStringLimitBeforeAllocating() throws {
        XCTAssertNil(LoomUnicode.withSkinTone(String(repeating: "\u{200D}", count: 500), String(repeating: "a", count: 1_000_000)))
        XCTAssertNil(LoomUnicode.withSkinTone("a\u{200D}b", "x", limit: 5))
        XCTAssertEqual(LoomUnicode.withSkinTone("a\u{200D}b", "x", limit: 6), "ax\u{200D}b")
        XCTAssertEqual(LoomUnicode.withSkinTone("ab", "", limit: 2), "ab")
        let doc = try LoomCompiler.compile("Text(emojiWithSkinTone(padStart(\"\", 500, \"\u{200D}\"), padStart(\"\", 1000000, \"a\")) ?? \"nil\")", trust: .untrusted)
        let runtime = LoomRuntime(document: doc, trust: .untrusted)
        _ = runtime.flush()
        XCTAssertEqual(runtime.root.style.text, "nil")
        XCTAssertNil(runtime.exceeded)
    }

    func testContainsAndCounterSegmentsHandleDecomposedAndNulSuffix() {
        let decomposed = "Юрии\u{0306}"
        XCTAssertTrue(LoomText.contains(decomposed, "й"))
        XCTAssertFalse(LoomText.contains("й", "й\0"))
        XCTAssertFalse(LoomText.contains("é", "é\0"))
        XCTAssertEqual(LoomCounterText.segments("5 й", count: "й\0").map(\.text), ["5 й"])
        XCTAssertEqual(LoomCounterText.segments(decomposed + " 5", count: "й").map(\.text), ["Юри", "и\u{0306}", " 5"])
    }

    func testPathDataSubnormalArcRadiiEmitLineWithoutTrapping() {
        for data in [
            "M0 0 A1e-154 1e-154 0 0 1 10 10",
            "M0 0 A1e-200 1e-200 0 0 1 10 10",
            "M0 0 A1e-200 5 0 0 1 10 10",
        ] {
            let recorder = PathRecorder()
            XCTAssertTrue(LoomPathData.parse(data, into: recorder), data)
            XCTAssertEqual(recorder.commands, ["M", "L"], data)
            XCTAssertEqual(recorder.endPoints.last, CGPoint(x: 10, y: 10), data)
        }
    }

    func testCounterSignDetectionHandlesMultiCharCurrencyPercentAndBidiMarks() {
        for (smaller, larger) in [
            ("-R$ 6,00", "-R$ 5,00"),
            ("-₪ 6.00", "-₪ 5.00"),
            ("-HK$6.00", "-HK$5.00"),
            ("-kr 6,00", "-kr 5,00"),
            ("-CHF 6.00", "-CHF 5.00"),
            ("-CA$6.00", "-CA$5.00"),
            ("-%6", "-%5"),
            ("\u{200E}-\u{200E}6", "\u{200E}-\u{200E}5"),
            ("\u{061C}-6", "\u{061C}-5"),
            ("Balance -CHF 6.00", "Balance -CHF 5.00"),
        ] {
            XCTAssertTrue(grows(smaller, larger), "\(smaller) -> \(larger)")
            XCTAssertFalse(grows(larger, smaller), "\(larger) -> \(smaller)")
        }
        XCTAssertEqual(LoomCounterText.numericValue(LoomCounterText.segments("COVID-19", count: "19")), 19)
        XCTAssertEqual(LoomCounterText.numericValue(LoomCounterText.segments("foo-bar 5", count: "5")), 5)
        XCTAssertEqual(LoomCounterText.numericValue(LoomCounterText.segments("Label - word 5", count: "5")), 5)
    }

    func testCounterDecimalPointRecognizesPriorGroupingSeparators() {
        for (smaller, larger) in [
            ("1,234.567", "1,234.6"),
            ("1.234,567", "1.234,6"),
            ("1 234,567", "1 234,6"),
            ("1\u{00A0}234,567", "1\u{00A0}234,6"),
            ("1\u{202F}234,567", "1\u{202F}234,6"),
            ("1'234.567", "1'234.6"),
            ("1\u{2019}234.567", "1\u{2019}234.6"),
            ("1,234.567", "1,235"),
        ] {
            XCTAssertTrue(grows(smaller, larger), "\(smaller) -> \(larger)")
            XCTAssertFalse(grows(larger, smaller), "\(larger) -> \(smaller)")
        }
        XCTAssertTrue(grows("999", "1.000"))
        XCTAssertFalse(grows("1.000", "999"))
    }

    func testCounterCompactUnitSuffixesCompareScaledValues() {
        for (smaller, larger) in [
            ("999", "1K"),
            ("999.9K", "1M"),
            ("9999", "10.0K"),
            ("999.9M", "1B"),
            ("999B", "1T"),
            ("1.25K", "2K"),
            ("-1K", "-999"),
        ] {
            XCTAssertTrue(grows(smaller, larger), "\(smaller) -> \(larger)")
            XCTAssertFalse(grows(larger, smaller), "\(larger) -> \(smaller)")
        }
        XCTAssertTrue(grows("999 ms", "1000 ms"))
        XCTAssertTrue(grows("2 KB", "3 KB"))
    }

    func testSpringResponseAndBounceRespectDurationAndSpringDuration() throws {
        let (bothDur, bothCurve) = LoomCurve.parse(.record([
            "spring": .double(0.5),
            "bounce": .double(0.2),
            "springDuration": .double(0.5),
            "duration": .double(0.2),
        ]))
        XCTAssertEqual(bothDur, 0.2)
        if case let .spring(_, _, _, springDuration)? = bothCurve?.kind {
            XCTAssertEqual(springDuration, 0.5)
        } else {
            XCTFail("expected spring curve")
        }

        let (zeroDur, zeroCurve) = LoomCurve.parse(.record([
            "spring": .double(0.5),
            "bounce": .double(0.2),
            "springDuration": .double(0.5),
            "duration": .double(0),
        ]))
        XCTAssertEqual(zeroDur, 0)
        XCTAssertNil(zeroCurve)

        let docTimed = try LoomCompiler.compile("Rect().animation(.spring(response: 0.5, bounce: 0.2), duration: 0.2)")
        let rtTimed = LoomRuntime(document: docTimed, trust: .app)
        _ = rtTimed.flush()
        XCTAssertEqual(rtTimed.root.style.animation, 0.2, accuracy: 1e-6)
        XCTAssertNotNil(rtTimed.root.style.animationCurve)

        let docZero = try LoomCompiler.compile("Rect().animation(.spring(response: 0.5, bounce: 0.2), duration: 0)")
        let rtZero = LoomRuntime(document: docZero, trust: .app)
        _ = rtZero.flush()
        XCTAssertEqual(rtZero.root.style.animation, 0)
        XCTAssertNil(rtZero.root.style.animationCurve)
    }

    func testPushNumericStripsLeadingBidiMarksBeforeSign() {
        for (old, new) in [
            ("\u{200E}-6", "\u{200E}-5"),
            ("\u{200E}-5", "\u{200E}1"),
            ("\u{200E}-3", "\u{200E}3"),
            ("\u{061C}-\u{0666}", "\u{061C}-\u{0665}"),
            ("\u{200E}\u{2212}\u{06F6}", "\u{200E}\u{2212}\u{06F5}"),
            ("\u{200F}-6", "\u{200F}-5"),
        ] {
            let push = LoomContentTransition.text("pushNumeric", from: old, to: new, reducesMotion: false)
            XCTAssertEqual(push?.entersFrom, -1, "\(old) -> \(new)")
        }
    }

    func testMarkdownCodeInteriorsSkipEscapedOpeningBackticks() throws {
        let document = try LoomCompiler.compile("state note = \"\"\nText(note).markdown(.rich)")
        let rt = LoomRuntime(document: document, initialState: ["note": .string(#"Close it with \` first, see [docs](https://example.com) or `help`"#)])
        _ = rt.flush()
        let rich = rt.root.textRuns.rich
        XCTAssertEqual(rich.string, "Close it with ` first, see docs or help")
        XCTAssertEqual(rich.links.map(\.target), ["https://example.com"])
        XCTAssertEqual(rich.runs.filter(\.code).count, 1)

        let units = Array(#"a \\`code` b"#.utf8)
        let interior = LoomMarkdown.codeInteriors(in: units)
        XCTAssertTrue(interior[5])
        XCTAssertTrue(interior[8])
        XCTAssertFalse(interior[10])
    }

    func testWholeDoubleValuesPrintWithoutFractionOrExponent() {
        XCTAssertEqual(Value.double(750_000_000_000_000).text, "750000000000000")
        XCTAssertEqual(Value.double(1_000_000_500_000_000).text, "1000000500000000")
        XCTAssertEqual(Value.double(1_500_000_500_000_000).text, "1500000500000000")
        XCTAssertEqual(Value.double(4_500_000_000_000_000).text, "4500000000000000")
        XCTAssertEqual(Value.double(12_000_000_500_000_000).text, "12000000500000000")
        XCTAssertEqual(Value.double(22_500_000_000_000_000).text, "22500000000000000")
        XCTAssertEqual(Value.double(3.5).text, "3.5")
        XCTAssertEqual(Value.double(1e20).text, String(1e20))
        XCTAssertEqual(Value.double(.nan).text, String(Double.nan))
        XCTAssertEqual(Value.double(.infinity).text, String(Double.infinity))
        XCTAssertEqual(Value.double(9_223_372_036_854_775_808.0).text, String(9_223_372_036_854_775_808.0))
        XCTAssertEqual(LoomLibraries.standard.callPure("format.double", [.double(1e16)]), .string("1e+16"))
    }

    func testSVGIgnoresEmptyAndUnknownVisibilityFillRuleAndClipRule() throws {
        let svg = """
        <svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 48 24">
          <defs>
            <clipPath id="c"><g clip-rule="evenodd"><path d="M0 0h10v10H0z M2 2h6v6H2z" clip-rule="undefined"/></g></clipPath>
          </defs>
          <g visibility="hidden"><rect width="24" height="24" fill="red" visibility=""/></g>
          <g fill-rule="evenodd"><path d="M24 0h24v24H24z M30 6h12v12H30z" fill-rule="undefined" clip-path="url(#c)"/></g>
        </svg>
        """
        let content = try LoomSVG.compile(svg).vector.content
        let drawn = content.nodes.filter { !$0.group }
        XCTAssertEqual(drawn.count, 1)
        XCTAssertTrue(drawn[0].evenOdd)
        let clipped = content.clipNodes.filter { !$0.group }
        XCTAssertEqual(clipped.count, 1)
        XCTAssertTrue(clipped[0].evenOdd)
    }

    func testBorderDefaultsWidthToOneWhenColorOpacityOrDashIsGiven() throws {
        let theme = LoomThemeVocabulary(colors: ["red", "separator"], fonts: ["body"])
        func compileStyle(_ modifier: String) throws -> ElementStyle {
            let doc = try LoomCompiler.compile("Rect()\(modifier).frame(width: 40, height: 40)", trust: .app, theme: theme)
            let runtime = LoomRuntime(document: doc, trust: .app)
            _ = runtime.flush()
            return runtime.root.style
        }
        XCTAssertEqual(try compileStyle(".border()").borderWidth, 1)
        XCTAssertEqual(try compileStyle(".border(.red)").borderWidth, 1)
        XCTAssertEqual(try compileStyle(".border(.red, opacity: 0.5)").borderWidth, 1)
        XCTAssertEqual(try compileStyle(".border(.red, dash: [4, 2])").borderWidth, 1)
        XCTAssertEqual(try compileStyle(".border(color: .red)").borderWidth, 1)
        XCTAssertEqual(try compileStyle(".border(dash: [4, 2])").borderWidth, 1)
        XCTAssertEqual(try compileStyle(".borderWidth(2).border(.red)").borderWidth, 2)
        XCTAssertEqual(try compileStyle(".border(.red, leading: 4)").borderWidth, 0)
    }
}
