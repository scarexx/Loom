import CLoomHost
import Foundation
import LoomCore
import LoomGeometry

struct Pulses {
    struct Pulse {
        let link: ElementLink
        let from: Double
        let start: Double

        func opacity(at time: Double) -> Double? { LoomRevealMotion.pulse(from: from, at: time - start) }
    }

    struct RevealScroll {
        let scroll: ElementLink
        let displacement: CGFloat
        let near: Bool
        let start: Double

        func offset(at time: Double) -> CGFloat? {
            let elapsed = time - start
            guard elapsed < LoomRevealMotion.duration else { return nil }
            return displacement * CGFloat(1 - LoomRevealMotion.revealProgress(near: near, at: elapsed))
        }
    }

    struct Flash {
        let row: ElementLink
        let host: ElementLink
        let scroll: ElementLink?
        let ink: Ink
        let start: Double
        let delay: Double

        func opacity(at time: Double) -> Double? { LoomRevealMotion.flashOpacity(at: time - start, delay: delay) }
        func isPending(at time: Double) -> Bool { delay > 0 && time - start < delay }
    }

    private var pulses: [Pulse] = []
    private var revealScrolls: [RevealScroll] = []
    private var flashes: [Flash] = []

    var isEmpty: Bool { pulses.isEmpty && revealScrolls.isEmpty && flashes.isEmpty }
    var hasFlashes: Bool { !flashes.isEmpty }

    subscript(_ e: Element) -> Pulse? { pulses.first { $0.link.element === e } }

    func revealScroll(for scroll: Element) -> RevealScroll? {
        revealScrolls.first { $0.scroll.element === scroll }
    }

    func revealOffset(of scroll: Element, at time: Double) -> CGFloat? {
        revealScroll(for: scroll)?.offset(at: time)
    }

    func flashes(for host: Element) -> [Flash] {
        flashes.filter { $0.host.element === host }
    }

    func flash(for row: Element) -> Flash? {
        flashes.first { $0.row.element === row }
    }

    mutating func begin(_ e: Element, from opacity: Double, at start: Double) {
        pulses.removeAll { $0.link.element === e }
        pulses.append(Pulse(link: e.link, from: opacity, start: start))
    }

    mutating func beginRevealScroll(_ scroll: Element, from startOffset: CGFloat, to targetOffset: CGFloat, near: Bool, at start: Double) {
        revealScrolls.removeAll { $0.scroll.element === scroll }
        let displacement = startOffset - targetOffset
        guard displacement != 0 else { return }
        revealScrolls.append(RevealScroll(scroll: scroll.link, displacement: displacement, near: near, start: start))
    }

    mutating func beginFlash(_ row: Element, in scroll: Element?, host: Element, ink: Ink, at start: Double, delay: Double) {
        flashes.removeAll { $0.row.element === row || $0.host.element === host }
        flashes.append(Flash(row: row.link, host: host.link, scroll: scroll?.link, ink: ink, start: start, delay: max(0, delay)))
    }

    mutating func cancelReveal(of scroll: Element, keepMotion: Bool, at time: Double) {
        flashes.removeAll { $0.scroll?.element === scroll && $0.isPending(at: time) }
        if !keepMotion { revealScrolls.removeAll { $0.scroll.element === scroll } }
    }

    mutating func removeSettled(at time: Double) {
        pulses.removeAll { $0.link.element == nil || $0.opacity(at: time) == nil }
        revealScrolls.removeAll { $0.scroll.element == nil || $0.offset(at: time) == nil }
        flashes.removeAll { $0.row.element == nil || $0.host.element == nil || $0.opacity(at: time) == nil }
    }
}

extension Painter {
    func pulsed(_ e: Element) -> Double? {
        guard !pulses.isEmpty, let pulse = pulses[e], let opacity = pulse.opacity(at: time) else { return nil }
        again(max(1.0 / 60, pulse.start - time))
        return opacity
    }

    func revealSlide(of e: Element) -> CGFloat {
        guard let offset = pulses.revealOffset(of: e, at: time) else { return 0 }
        again(1.0 / 60)
        return offset
    }

    func paintFlashes(for host: Element, on c: Canvas, bounds: CGRect) {
        guard pulses.hasFlashes else { return }
        for flash in pulses.flashes(for: host) {
            guard let row = flash.row.element, !row.style.hidden, let opacity = flash.opacity(at: time) else { continue }
            if opacity <= 0 {
                again(max(1.0 / 60, flash.start + flash.delay - time))
                continue
            }
            let scroll = flash.scroll?.element
            let (_, rawFrame) = LoomRevealFlashGeometry.placement(
                row: row, scroll: scroll, boundsWidth: bounds.width, content: host,
                absoluteFrame: LoomFocusTraversal.absoluteFrame,
                cardHost: { $0 }, scrollHost: { $0 }
            )
            let frame = scroll == nil && LoomRevealFlashGeometry.revealCard(row, below: nil) == nil
                ? rawFrame.offsetBy(dx: 0, dy: -LoomFocusTraversal.absoluteFrame(host).minY)
                : rawFrame
            c.fill(frame, flash.ink.faded(opacity))
            again(1.0 / 60)
        }
    }
}

#if LOOM_PORTABLE
extension Screen {
    public func pulse(_ element: Element, since: TimeInterval) {
        let now = clock.now, shown = painter.pulses[element]?.opacity(at: now) ?? painter.shown(element).look.opacity
        painter.pulses.begin(element, from: shown, at: now - LoomHostClock.now + since)
        loom_host_redraw()
    }

    func revealOffset(of scroll: Element) -> CGFloat {
        painter.pulses.revealOffset(of: scroll, at: clock.now) ?? 0
    }

    func revealScroll(_ scroll: Element, from startOffset: CGFloat, to targetOffset: CGFloat, near: Bool) {
        painter.pulses.beginRevealScroll(scroll, from: startOffset, to: targetOffset, near: near, at: clock.now)
        loom_host_redraw()
    }

    func flashReveal(_ row: Element, in scroll: Element?, color: LoomColor, delay: Double) {
        guard let ink = Ink(color), let root = runtime.root else { return }
        let host = LoomRevealFlashGeometry.revealCard(row, below: scroll) ?? scroll ?? root
        painter.pulses.beginFlash(row, in: scroll, host: host, ink: ink, at: clock.now, delay: delay)
        loom_host_redraw()
    }

    func cancelReveal(of scroll: Element, keepMotion: Bool) {
        painter.pulses.cancelReveal(of: scroll, keepMotion: keepMotion, at: clock.now)
        loom_host_redraw()
    }
}
#endif
