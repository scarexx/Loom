import Foundation
import LoomGeometry

enum LoomIconBitmapDrawPlan {
    enum Action: Equatable {
        case skip
        case drawImage
        case paintMask
        case paintSourceIn
    }

    struct DeviceMatrix: Equatable {
        let a: CGFloat
        let b: CGFloat
        let c: CGFloat
        let d: CGFloat

        var transform: CGAffineTransform {
            CGAffineTransform(a: a, b: b, c: c, d: d, tx: 0, ty: 0)
        }
    }

    static func resolveAction(rect: CGRect, hasFill: Bool, isMask: Bool) -> Action {
        guard rect.width > 0, rect.height > 0 else { return .skip }
        guard hasFill else { return .drawImage }
        return isMask ? .paintMask : .paintSourceIn
    }

    static func maskTransform(pixelWidth: Int, pixelHeight: Int, size: CGSize) -> CGAffineTransform {
        let scale = CGAffineTransform(scaleX: CGFloat(pixelWidth) / size.width, y: CGFloat(pixelHeight) / size.height)
        let flip = CGAffineTransform(a: 1, b: 0, c: 0, d: -1, tx: 0, ty: size.height)
        return flip.concatenating(scale)
    }

    static func unflippedTranslationY(for rect: CGRect) -> CGFloat {
        rect.minY + rect.maxY
    }

    static func unflippedTransform(for rect: CGRect) -> CGAffineTransform {
        CGAffineTransform(a: 1, b: 0, c: 0, d: -1, tx: 0, ty: unflippedTranslationY(for: rect))
    }
}
