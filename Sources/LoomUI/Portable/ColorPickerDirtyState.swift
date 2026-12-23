import Foundation

struct ColorPickerDirty: OptionSet, Equatable {
    let rawValue: Int
    static let plane = ColorPickerDirty(rawValue: 1)
    static let bar = ColorPickerDirty(rawValue: 2)
    static let knob = ColorPickerDirty(rawValue: 4)
    static let all: ColorPickerDirty = [.plane, .bar, .knob]

    static func diff(from old: LoomHSV, to next: LoomHSV) -> ColorPickerDirty {
        guard next != old else { return [] }
        var changed: ColorPickerDirty = [.knob]
        if next.brightness != old.brightness { changed.insert(.plane) }
        if next.hue != old.hue || next.saturation != old.saturation { changed.insert(.bar) }
        return changed
    }
}

struct ColorPickerDrawKey<Space: Equatable>: Equatable {
    var size: CGSize
    var scale: CGFloat
    var space: Space

    func invalidates(_ previous: Self?) -> Bool {
        previous != self
    }
}

public extension LoomHSV {
    init(red: CGFloat, green: CGFloat, blue: CGFloat) {
        let maxValue = max(red, max(green, blue))
        let minValue = min(red, min(green, blue))
        let delta = maxValue - minValue
        let hue: CGFloat
        if delta == 0 {
            hue = 0
        } else if maxValue == red {
            let segment = (green - blue) / delta
            hue = (segment < 0 ? segment + 6 : segment) / 6
        } else if maxValue == green {
            hue = ((blue - red) / delta + 2) / 6
        } else {
            hue = ((red - green) / delta + 4) / 6
        }
        let saturation = maxValue == 0 ? 0 : delta / maxValue
        self.init(hue: hue, saturation: saturation, brightness: maxValue)
    }

    init?(hex: String) {
        guard let packed = LoomHSV.rgb(hex) else { return nil }
        self.init(
            red: CGFloat((packed >> 16) & 0xff) / 255,
            green: CGFloat((packed >> 8) & 0xff) / 255,
            blue: CGFloat(packed & 0xff) / 255
        )
    }
}
