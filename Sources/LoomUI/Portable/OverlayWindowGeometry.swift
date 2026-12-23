import Foundation

public enum OverlayWindowGeometry {
    public static func spanning(_ rects: [CGRect]) -> CGRect {
        let union = rects.reduce(CGRect.null) { $0.union($1) }
        guard !union.isNull else { return .null }
        let minX = floor(union.minX)
        let minY = floor(union.minY)
        let maxX = ceil(union.maxX)
        let maxY = ceil(union.maxY)
        return CGRect(x: minX, y: minY, width: maxX - minX, height: maxY - minY)
    }

    public static func commonScreen(_ rects: [CGRect], screens: [CGRect]) -> CGRect? {
        guard !rects.isEmpty else { return nil }
        return screens.first { screen in
            rects.allSatisfy { screen.contains(CGPoint(x: $0.midX, y: $0.midY)) }
        }
    }

    public static func screenFrame(spanning rects: [CGRect], margin: CGFloat = 0, screens: [CGRect]) -> CGRect? {
        guard let screen = commonScreen(rects, screens: screens) else { return nil }
        let frame = rects.reduce(CGRect.null) { $0.union($1) }.insetBy(dx: -margin, dy: -margin).intersection(screen)
        return frame.isEmpty ? nil : frame
    }

    public static func borrowedAnchorIndex(for index: Int?) -> Int? {
        guard let index, index > 0 else { return nil }
        return index - 1
    }
}
