import Foundation
import LoomTools
import XCTest

final class DocDetailPolicyTests: XCTestCase {
    func testPreviewPresentationMatchesAttachmentKind() {
        let none = DocDetailPolicy.previewPresentation(for: .none)
        XCTAssertTrue(none.isCardHidden)
        XCTAssertTrue(none.isSwatchHidden)
        XCTAssertTrue(none.isImageHidden)

        let color = DocDetailPolicy.previewPresentation(for: .color)
        XCTAssertFalse(color.isCardHidden)
        XCTAssertFalse(color.isSwatchHidden)
        XCTAssertTrue(color.isImageHidden)

        let image = DocDetailPolicy.previewPresentation(for: .image)
        XCTAssertFalse(image.isCardHidden)
        XCTAssertTrue(image.isSwatchHidden)
        XCTAssertFalse(image.isImageHidden)
    }

    func testDetailVisibilityGatesAllSectionsByEntryAndContent() {
        let empty = DocDetailPolicy.detailVisibility(
            hasEntry: false,
            body: "Docs",
            hasTrust: true,
            hasParameters: true,
            hasReturns: true,
            hasExample: true,
            hasSnippet: true,
            footerHint: "Hint"
        )
        XCTAssertTrue(empty.isScrollHidden)
        XCTAssertFalse(empty.isEmptyHidden)
        XCTAssertTrue(empty.isTrustHidden)
        XCTAssertTrue(empty.isBodyHidden)
        XCTAssertTrue(empty.isParametersHidden)
        XCTAssertTrue(empty.isReturnsHidden)
        XCTAssertTrue(empty.isExampleHidden)
        XCTAssertTrue(empty.isSnippetHidden)
        XCTAssertTrue(empty.isFooterHidden)

        let populated = DocDetailPolicy.detailVisibility(
            hasEntry: true,
            body: "Summary",
            hasTrust: true,
            hasParameters: false,
            hasReturns: true,
            hasExample: false,
            hasSnippet: true,
            footerHint: ""
        )
        XCTAssertFalse(populated.isScrollHidden)
        XCTAssertTrue(populated.isEmptyHidden)
        XCTAssertFalse(populated.isTrustHidden)
        XCTAssertFalse(populated.isBodyHidden)
        XCTAssertTrue(populated.isParametersHidden)
        XCTAssertFalse(populated.isReturnsHidden)
        XCTAssertTrue(populated.isExampleHidden)
        XCTAssertFalse(populated.isSnippetHidden)
        XCTAssertTrue(populated.isFooterHidden)

        let withFooter = DocDetailPolicy.detailVisibility(
            hasEntry: true,
            body: "",
            hasTrust: false,
            hasParameters: true,
            hasReturns: false,
            hasExample: true,
            hasSnippet: false,
            footerHint: "Click to inspect"
        )
        XCTAssertTrue(withFooter.isBodyHidden)
        XCTAssertTrue(withFooter.isTrustHidden)
        XCTAssertFalse(withFooter.isParametersHidden)
        XCTAssertFalse(withFooter.isExampleHidden)
        XCTAssertFalse(withFooter.isFooterHidden)
    }

    func testCompletionPaneLayoutHandlesDetailAndCompactBounds() {
        let withDetail = DocDetailPolicy.completionPaneLayout(
            bounds: CGRect(x: 0, y: 0, width: 520, height: 274),
            listWidth: 260,
            hasDetail: true
        )
        XCTAssertEqual(withDetail.scrollFrame, CGRect(x: 0, y: 4, width: 260, height: 266))
        XCTAssertEqual(withDetail.dividerFrame, CGRect(x: 260, y: 0, width: 1, height: 274))
        XCTAssertEqual(withDetail.detailFrame, CGRect(x: 261, y: 0, width: 259, height: 274))

        let listOnly = DocDetailPolicy.completionPaneLayout(
            bounds: CGRect(x: 0, y: 0, width: 260, height: 4),
            listWidth: 260,
            hasDetail: false
        )
        XCTAssertEqual(listOnly.scrollFrame, CGRect(x: 0, y: 4, width: 260, height: 0))
        XCTAssertNil(listOnly.dividerFrame)
        XCTAssertNil(listOnly.detailFrame)

        let narrow = DocDetailPolicy.completionPaneLayout(
            bounds: CGRect(x: 0, y: 0, width: 200, height: 100),
            listWidth: 260,
            hasDetail: true
        )
        XCTAssertEqual(narrow.detailFrame, CGRect(x: 261, y: 0, width: 0, height: 100))
    }

    func testPopoverFadeHitTestChromeAndSplitRules() {
        XCTAssertEqual(DocDetailPolicy.popoverFadeDuration(reduceMotion: false, parentCanBecomeKey: true, isAlreadyVisible: false), 0.12)
        XCTAssertNil(DocDetailPolicy.popoverFadeDuration(reduceMotion: true, parentCanBecomeKey: true, isAlreadyVisible: false))
        XCTAssertNil(DocDetailPolicy.popoverFadeDuration(reduceMotion: false, parentCanBecomeKey: false, isAlreadyVisible: false))
        XCTAssertNil(DocDetailPolicy.popoverFadeDuration(reduceMotion: false, parentCanBecomeKey: true, isAlreadyVisible: true))

        let frame = CGRect(x: 100, y: 100, width: 200, height: 120)
        XCTAssertTrue(DocDetailPolicy.popoverContains(screenPoint: CGPoint(x: 93, y: 150), panelFrame: frame, isVisible: true))
        XCTAssertFalse(DocDetailPolicy.popoverContains(screenPoint: CGPoint(x: 91, y: 150), panelFrame: frame, isVisible: true))
        XCTAssertFalse(DocDetailPolicy.popoverContains(screenPoint: CGPoint(x: 150, y: 150), panelFrame: frame, isVisible: false))

        let menu = DocDetailPolicy.popupChrome(menuStyle: true)
        XCTAssertEqual(menu.borderWidth, 0.75)
        XCTAssertEqual(menu.separatorAlpha, 0.8)
        XCTAssertTrue(menu.usesMenuMaterial)

        let popover = DocDetailPolicy.popupChrome(menuStyle: false)
        XCTAssertEqual(popover.borderWidth, 0.5)
        XCTAssertEqual(popover.separatorAlpha, 1.0)
        XCTAssertFalse(popover.usesMenuMaterial)

        XCTAssertEqual(DocDetailPolicy.fittingHeight(measuredStackHeight: 40), 96)
        XCTAssertEqual(DocDetailPolicy.fittingHeight(measuredStackHeight: 140), 144)

        XCTAssertNil(DocDetailPolicy.librarySplitPosition(height: 320, alreadyPlaced: false))
        XCTAssertNil(DocDetailPolicy.librarySplitPosition(height: 400, alreadyPlaced: true))
        XCTAssertEqual(DocDetailPolicy.librarySplitPosition(height: 401, alreadyPlaced: false), 201)
    }

    func testEntryCellMetricsAndBrowserHeaderPresentation() {
        let completion = DocDetailPolicy.entryCellMetrics(completion: true)
        XCTAssertEqual(completion.topInset, 5)
        XCTAssertEqual(completion.nameSpacing, 7)
        XCTAssertEqual(completion.trustSpacing, 6)
        XCTAssertEqual(completion.summaryTopSpacing, 3)
        XCTAssertEqual(completion.summaryFontSize, 10.5)
        XCTAssertTrue(completion.nameUsesRegularWeight)

        let browser = DocDetailPolicy.entryCellMetrics(completion: false)
        XCTAssertEqual(browser.topInset, 4)
        XCTAssertEqual(browser.nameSpacing, 6)
        XCTAssertEqual(browser.trustSpacing, 4)
        XCTAssertEqual(browser.summaryTopSpacing, 2)
        XCTAssertEqual(browser.summaryFontSize, 10)
        XCTAssertFalse(browser.nameUsesRegularWeight)

        let withBadge = DocDetailPolicy.browserHeader(title: "views", count: 14, hasBadge: true)
        XCTAssertEqual(withBadge.title, "VIEWS")
        XCTAssertEqual(withBadge.countText, "14")
        XCTAssertFalse(withBadge.isBadgeHidden)

        let plain = DocDetailPolicy.browserHeader(title: "stdlib", count: 0, hasBadge: false)
        XCTAssertEqual(plain.title, "STDLIB")
        XCTAssertEqual(plain.countText, "0")
        XCTAssertTrue(plain.isBadgeHidden)
    }
}
