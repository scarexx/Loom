import Foundation
import LoomCore

final class LoomOverlayRegistry<Entry> {
    static var appLimit: Int { 64 }
    static var untrustedLimit: Int { 8 }
    static var defaultPlayDuration: Double { 3 }
    static var defaultFlyDuration: Double { 0.2 }

    private var running: [ObjectIdentifier: Entry] = [:]

    var isEmpty: Bool { running.isEmpty }
    var count: Int { running.count }

    static func limit(for trust: LoomTrust) -> Int {
        trust == .app ? appLimit : untrustedLimit
    }

    static func centeredFrame(center: CGPoint, size: CGSize) -> CGRect {
        CGRect(x: center.x - size.width / 2, y: center.y - size.height / 2, width: size.width, height: size.height)
    }

    func canAdd(limit: Int) -> Bool {
        running.count < limit
    }

    func insert(_ entry: Entry, for key: ObjectIdentifier) {
        running[key] = entry
    }

    func remove(_ key: ObjectIdentifier) -> Entry? {
        running.removeValue(forKey: key)
    }

    func drain() -> [Entry] {
        let entries = Array(running.values)
        running.removeAll()
        return entries
    }
}
