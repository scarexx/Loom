import XCTest
import LoomCore
@testable import LoomUI

final class GlassWaveStateTests: XCTestCase {
    func testModeAndAnimatesPredicates() {
        XCTAssertEqual(LoomGlassWaveState.mode(flat: true, hasBackdrop: true), .flat)
        XCTAssertEqual(LoomGlassWaveState.mode(flat: true, hasBackdrop: false), .flat)
        XCTAssertEqual(LoomGlassWaveState.mode(flat: false, hasBackdrop: true), .glass)
        XCTAssertEqual(LoomGlassWaveState.mode(flat: false, hasBackdrop: false), .plain)

        var spec = LoomGlassWaveSpec()
        spec.animated = true
        spec.flat = false
        XCTAssertTrue(LoomGlassWaveState.animates(spec: spec, reducesMotion: false, discSettled: nil, isActive: true))
        XCTAssertFalse(LoomGlassWaveState.animates(spec: spec, reducesMotion: false, discSettled: nil, isActive: false))
        XCTAssertFalse(LoomGlassWaveState.animates(spec: spec, reducesMotion: true, discSettled: nil, isActive: true))
        XCTAssertTrue(LoomGlassWaveState.animates(spec: spec, reducesMotion: false, discSettled: false, isActive: false))
        XCTAssertFalse(LoomGlassWaveState.animates(spec: spec, reducesMotion: false, discSettled: true, isActive: true))

        spec.flat = true
        XCTAssertFalse(LoomGlassWaveState.animates(spec: spec, reducesMotion: false, discSettled: false, isActive: true))
    }

    func testConfigUpdateDetection() {
        let base = LoomGlassWaveSpec()
        let initial = LoomGlassWaveConfigUpdate.compare(hasModel: false, previous: base, next: base, previousDark: false, dark: false)
        XCTAssertEqual(initial, LoomGlassWaveConfigUpdate(fresh: true, changed: true, resized: false))

        let unchanged = LoomGlassWaveConfigUpdate.compare(hasModel: true, previous: base, next: base, previousDark: false, dark: false)
        XCTAssertEqual(unchanged, LoomGlassWaveConfigUpdate(fresh: false, changed: false, resized: false))

        let darkened = LoomGlassWaveConfigUpdate.compare(hasModel: true, previous: base, next: base, previousDark: false, dark: true)
        XCTAssertEqual(darkened, LoomGlassWaveConfigUpdate(fresh: false, changed: true, resized: false))

        var reseeded = base
        reseeded.seed = 42
        let fresh = LoomGlassWaveConfigUpdate.compare(hasModel: true, previous: base, next: reseeded, previousDark: false, dark: false)
        XCTAssertEqual(fresh, LoomGlassWaveConfigUpdate(fresh: true, changed: true, resized: false))

        var taller = base
        taller.rest = base.rest + 10
        let resized = LoomGlassWaveConfigUpdate.compare(hasModel: true, previous: base, next: taller, previousDark: false, dark: false)
        XCTAssertEqual(resized, LoomGlassWaveConfigUpdate(fresh: false, changed: true, resized: true))
    }

    func testColorFadeAndFrameRules() {
        var fade = LoomGlassWaveColorFade(from: [0, 0, 0, 1])
        XCTAssertEqual(fade.interpolate(to: [1, 0.5, 0, 1]), [0, 0, 0, 1])
        XCTAssertTrue(fade.advance(by: 0.15))
        let mid = fade.interpolate(to: [1, 0.5, 0, 1])
        XCTAssertEqual(mid[0], 0.5, accuracy: 1e-5)
        XCTAssertEqual(mid[1], 0.25, accuracy: 1e-5)
        XCTAssertFalse(fade.advance(by: 0.2))
        XCTAssertEqual(fade.interpolate(to: [1, 0.5, 0, 1]), [1, 0.5, 0, 1])
        XCTAssertEqual(fade.interpolate(to: [1, 0]), [1, 0])

        XCTAssertEqual(LoomGlassWaveState.frameStep(0), 1 / 60, accuracy: 1e-9)
        XCTAssertEqual(LoomGlassWaveState.frameStep(-1), 1 / 60, accuracy: 1e-9)
        XCTAssertEqual(LoomGlassWaveState.frameStep(0.02), 0.02, accuracy: 1e-9)
        XCTAssertEqual(LoomGlassWaveState.frameStep(0.25), 0.05, accuracy: 1e-9)

        XCTAssertTrue(LoomGlassWaveState.wantsFrames(visible: true, hasModel: true, animates: false, hasFade: true))
        XCTAssertFalse(LoomGlassWaveState.wantsFrames(visible: false, hasModel: true, animates: true, hasFade: true))
        XCTAssertFalse(LoomGlassWaveState.wantsFrames(visible: true, hasModel: false, animates: true, hasFade: true))
        XCTAssertFalse(LoomGlassWaveState.wantsFrames(visible: true, hasModel: true, animates: false, hasFade: false))

        XCTAssertTrue(LoomGlassWaveState.shouldFadeColor(hadPalette: true, visible: true, reducesMotion: false, hasFrameDriver: true, hasShown: true))
        XCTAssertFalse(LoomGlassWaveState.shouldFadeColor(hadPalette: false, visible: true, reducesMotion: false, hasFrameDriver: true, hasShown: true))
        XCTAssertFalse(LoomGlassWaveState.shouldFadeColor(hadPalette: true, visible: true, reducesMotion: true, hasFrameDriver: true, hasShown: true))
        XCTAssertFalse(LoomGlassWaveState.shouldFadeColor(hadPalette: true, visible: true, reducesMotion: false, hasFrameDriver: false, hasShown: true))
        XCTAssertFalse(LoomGlassWaveState.shouldFadeColor(hadPalette: true, visible: true, reducesMotion: false, hasFrameDriver: true, hasShown: false))
    }

    func testMaskLayoutGeometryAndLocations() {
        var spec = LoomGlassWaveSpec()
        spec.rest = 40
        let narrow = LoomGlassWaveMaskLayout(size: CGSize(width: 24, height: 100), spec: spec)
        XCTAssertEqual(narrow.frame, CGRect(x: 0, y: 0, width: 24, height: 100))
        XCTAssertEqual(narrow.barRect, CGRect(x: 0, y: 0, width: 24, height: 40))
        XCTAssertEqual(narrow.barRadius, 12)
        XCTAssertEqual(narrow.overflowRect, CGRect(x: 0, y: 40, width: 24, height: 60))

        let wide = LoomGlassWaveMaskLayout(size: CGSize(width: 200, height: 30), spec: spec)
        XCTAssertEqual(wide.barRadius, 20)
        XCTAssertEqual(wide.overflowRect, CGRect(x: 0, y: 40, width: 200, height: 0))
        let edge = Double(spec.edgeInset(width: 200))
        XCTAssertEqual(wide.overflowLocations.count, 6)
        XCTAssertEqual(wide.overflowLocations, [0, edge * 0.5, edge, 1 - edge, 1 - edge * 0.5, 1])
    }
}
