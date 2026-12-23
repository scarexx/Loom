import Foundation

public struct LoomMaterialKey: Hashable {
    public let material: Int
    public let dark: Bool
    public let reduced: Bool
    public let inactive: Bool
    public let behindWindow: Bool

    public init(material: Int, dark: Bool, reduced: Bool, inactive: Bool = false, behindWindow: Bool = false) {
        self.material = material
        self.dark = dark
        self.reduced = reduced
        self.inactive = inactive
        self.behindWindow = behindWindow
    }

    public func keepsWholeView(isFull: (Int) -> Bool) -> Bool {
        inactive || behindWindow || isFull(material)
    }

    public func with(inactive: Bool) -> LoomMaterialKey {
        LoomMaterialKey(material: material, dark: dark, reduced: reduced, inactive: inactive, behindWindow: behindWindow)
    }

    public var withinWindow: LoomMaterialKey {
        LoomMaterialKey(material: material, dark: dark, reduced: reduced, inactive: inactive, behindWindow: false)
    }
}

public enum LoomMaterialPolicy {
    public static let cacheLimit = 16
    public static let appearanceBasedRaw = 0
    public static let lightRaw = 1
    public static let darkRaw = 2
    public static let ultraDarkRaw = 9

    public enum Name: Equatable {
        case window
        case light
        case ultraDark
        case dark
        case hudWindow
        case titlebar
        case menu
        case popover
        case selection
    }

    public static func materialName(_ name: String) -> Name? {
        switch name {
        case "window": return .window
        case "light": return .light
        case "ultraDark": return .ultraDark
        case "dark": return .dark
        case "hudWindow": return .hudWindow
        case "titlebar": return .titlebar
        case "menu": return .menu
        case "popover": return .popover
        case "selection": return .selection
        default: return nil
        }
    }

    public static func isFull(_ material: Int, menuRaw: Int, selectionRaw: Int) -> Bool {
        material == lightRaw || material == ultraDarkRaw || material == darkRaw || material == menuRaw || material == selectionRaw
    }

    public static func shouldEvict(count: Int, limit: Int = cacheLimit) -> Bool {
        count >= limit
    }

    public static func store<Key: Hashable, Value>(_ value: Value, for key: Key, in cache: inout [Key: Value], limit: Int = cacheLimit) {
        if shouldEvict(count: cache.count, limit: limit) { cache.removeAll() }
        cache[key] = value
    }

    public static func recordMissing<Key: Hashable>(_ key: Key, in missing: inout Set<Key>, limit: Int = cacheLimit) {
        if shouldEvict(count: missing.count, limit: limit) { missing.removeAll() }
        missing.insert(key)
    }
}
