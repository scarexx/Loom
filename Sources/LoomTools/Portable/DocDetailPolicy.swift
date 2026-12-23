import Foundation

public enum DocDetailPolicy {
    public static let minimumFittingHeight: CGFloat = 96
    public static let fittingHeightStackPadding: CGFloat = 4
    public static let popoverHitInset: CGFloat = 8
    public static let popoverAnimationDuration: Double = 0.12
    public static let librarySplitThreshold: CGFloat = 320
    public static let librarySplitFraction: CGFloat = 0.50
    public static let completionVerticalInset: CGFloat = 4

    public enum PreviewKind: Equatable, Sendable {
        case none
        case color
        case image
    }

    public struct PreviewPresentation: Equatable, Sendable {
        public let isCardHidden: Bool
        public let isSwatchHidden: Bool
        public let isImageHidden: Bool

        public init(isCardHidden: Bool, isSwatchHidden: Bool, isImageHidden: Bool) {
            self.isCardHidden = isCardHidden
            self.isSwatchHidden = isSwatchHidden
            self.isImageHidden = isImageHidden
        }
    }

    public struct DetailVisibility: Equatable, Sendable {
        public let isScrollHidden: Bool
        public let isEmptyHidden: Bool
        public let isTrustHidden: Bool
        public let isBodyHidden: Bool
        public let isParametersHidden: Bool
        public let isReturnsHidden: Bool
        public let isExampleHidden: Bool
        public let isSnippetHidden: Bool
        public let isFooterHidden: Bool

        public init(
            isScrollHidden: Bool,
            isEmptyHidden: Bool,
            isTrustHidden: Bool,
            isBodyHidden: Bool,
            isParametersHidden: Bool,
            isReturnsHidden: Bool,
            isExampleHidden: Bool,
            isSnippetHidden: Bool,
            isFooterHidden: Bool
        ) {
            self.isScrollHidden = isScrollHidden
            self.isEmptyHidden = isEmptyHidden
            self.isTrustHidden = isTrustHidden
            self.isBodyHidden = isBodyHidden
            self.isParametersHidden = isParametersHidden
            self.isReturnsHidden = isReturnsHidden
            self.isExampleHidden = isExampleHidden
            self.isSnippetHidden = isSnippetHidden
            self.isFooterHidden = isFooterHidden
        }
    }

    public struct CompletionPaneLayout: Equatable, Sendable {
        public let scrollFrame: CGRect
        public let dividerFrame: CGRect?
        public let detailFrame: CGRect?

        public init(scrollFrame: CGRect, dividerFrame: CGRect?, detailFrame: CGRect?) {
            self.scrollFrame = scrollFrame
            self.dividerFrame = dividerFrame
            self.detailFrame = detailFrame
        }
    }

    public struct PopupChrome: Equatable, Sendable {
        public let borderWidth: CGFloat
        public let separatorAlpha: CGFloat
        public let usesMenuMaterial: Bool

        public init(borderWidth: CGFloat, separatorAlpha: CGFloat, usesMenuMaterial: Bool) {
            self.borderWidth = borderWidth
            self.separatorAlpha = separatorAlpha
            self.usesMenuMaterial = usesMenuMaterial
        }
    }

    public struct EntryCellMetrics: Equatable, Sendable {
        public let topInset: CGFloat
        public let nameSpacing: CGFloat
        public let trustSpacing: CGFloat
        public let summaryTopSpacing: CGFloat
        public let summaryFontSize: CGFloat
        public let nameUsesRegularWeight: Bool

        public init(
            topInset: CGFloat,
            nameSpacing: CGFloat,
            trustSpacing: CGFloat,
            summaryTopSpacing: CGFloat,
            summaryFontSize: CGFloat,
            nameUsesRegularWeight: Bool
        ) {
            self.topInset = topInset
            self.nameSpacing = nameSpacing
            self.trustSpacing = trustSpacing
            self.summaryTopSpacing = summaryTopSpacing
            self.summaryFontSize = summaryFontSize
            self.nameUsesRegularWeight = nameUsesRegularWeight
        }
    }

    public struct BrowserHeaderPresentation: Equatable, Sendable {
        public let title: String
        public let countText: String
        public let isBadgeHidden: Bool

        public init(title: String, countText: String, isBadgeHidden: Bool) {
            self.title = title
            self.countText = countText
            self.isBadgeHidden = isBadgeHidden
        }
    }

    public static func previewPresentation(for kind: PreviewKind) -> PreviewPresentation {
        switch kind {
        case .none:
            return PreviewPresentation(isCardHidden: true, isSwatchHidden: true, isImageHidden: true)
        case .color:
            return PreviewPresentation(isCardHidden: false, isSwatchHidden: false, isImageHidden: true)
        case .image:
            return PreviewPresentation(isCardHidden: false, isSwatchHidden: true, isImageHidden: false)
        }
    }

    public static func detailVisibility(
        hasEntry: Bool,
        body: String,
        hasTrust: Bool,
        hasParameters: Bool,
        hasReturns: Bool,
        hasExample: Bool,
        hasSnippet: Bool,
        footerHint: String?
    ) -> DetailVisibility {
        let hasFooter = !(footerHint ?? "").isEmpty
        return DetailVisibility(
            isScrollHidden: !hasEntry,
            isEmptyHidden: hasEntry,
            isTrustHidden: !hasEntry || !hasTrust,
            isBodyHidden: !hasEntry || body.isEmpty,
            isParametersHidden: !hasEntry || !hasParameters,
            isReturnsHidden: !hasEntry || !hasReturns,
            isExampleHidden: !hasEntry || !hasExample,
            isSnippetHidden: !hasEntry || !hasSnippet,
            isFooterHidden: !hasEntry || !hasFooter
        )
    }

    public static func fittingHeight(measuredStackHeight: CGFloat) -> CGFloat {
        max(minimumFittingHeight, measuredStackHeight + fittingHeightStackPadding)
    }

    public static func popupChrome(menuStyle: Bool) -> PopupChrome {
        PopupChrome(
            borderWidth: menuStyle ? 0.75 : 0.5,
            separatorAlpha: menuStyle ? 0.8 : 1.0,
            usesMenuMaterial: menuStyle
        )
    }

    public static func completionPaneLayout(bounds: CGRect, listWidth: CGFloat, hasDetail: Bool) -> CompletionPaneLayout {
        let scrollHeight = max(0, bounds.height - completionVerticalInset * 2)
        let scrollFrame = CGRect(x: 0, y: completionVerticalInset, width: listWidth, height: scrollHeight)
        guard hasDetail else {
            return CompletionPaneLayout(scrollFrame: scrollFrame, dividerFrame: nil, detailFrame: nil)
        }
        let dividerFrame = CGRect(x: listWidth, y: 0, width: 1, height: bounds.height)
        let detailWidth = max(0, bounds.width - listWidth - 1)
        let detailFrame = CGRect(x: listWidth + 1, y: 0, width: detailWidth, height: bounds.height)
        return CompletionPaneLayout(scrollFrame: scrollFrame, dividerFrame: dividerFrame, detailFrame: detailFrame)
    }

    public static func popoverFadeDuration(reduceMotion: Bool, parentCanBecomeKey: Bool, isAlreadyVisible: Bool) -> Double? {
        guard !reduceMotion, parentCanBecomeKey, !isAlreadyVisible else { return nil }
        return popoverAnimationDuration
    }

    public static func popoverContains(screenPoint: CGPoint, panelFrame: CGRect, isVisible: Bool) -> Bool {
        guard isVisible else { return false }
        return panelFrame.insetBy(dx: -popoverHitInset, dy: -popoverHitInset).contains(screenPoint)
    }

    public static func librarySplitPosition(height: CGFloat, alreadyPlaced: Bool) -> CGFloat? {
        guard !alreadyPlaced, height > librarySplitThreshold else { return nil }
        return (height * librarySplitFraction).rounded()
    }

    public static func entryCellMetrics(completion: Bool) -> EntryCellMetrics {
        if completion {
            return EntryCellMetrics(
                topInset: 5,
                nameSpacing: 7,
                trustSpacing: 6,
                summaryTopSpacing: 3,
                summaryFontSize: 10.5,
                nameUsesRegularWeight: true
            )
        }
        return EntryCellMetrics(
            topInset: 4,
            nameSpacing: 6,
            trustSpacing: 4,
            summaryTopSpacing: 2,
            summaryFontSize: 10,
            nameUsesRegularWeight: false
        )
    }

    public static func browserHeader(title: String, count: Int, hasBadge: Bool) -> BrowserHeaderPresentation {
        BrowserHeaderPresentation(
            title: title.uppercased(),
            countText: "\(count)",
            isBadgeHidden: !hasBadge
        )
    }
}
