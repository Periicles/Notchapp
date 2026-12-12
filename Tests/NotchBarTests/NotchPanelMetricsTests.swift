@testable import NotchBar
import XCTest

final class NotchPanelMetricsTests: XCTestCase {
    // The settings orb is an overlay, so it paints over the content's top-trailing
    // corner unless the content insets itself. Before this was derived, the orb
    // covered the last 24pt of the in-progress layout's time range.
    func test_contentTrailingClearance_leavesTheOrbAGapOverTheContent() {
        XCTAssertEqual(
            NotchPanelMetrics.effectiveOrbClearance,
            NotchPanelMetrics.orbClearanceGap,
            accuracy: 0.001
        )
    }

    func test_contentTrailingClearance_isPositive_soTheRowActuallyInsets() {
        XCTAssertGreaterThan(NotchPanelMetrics.contentTrailingClearance, 0)
    }

    // A row inset by the clearance must stop before the orb starts, whatever the
    // panel width — both edges are measured from the trailing edge.
    func test_titleRowStopsBeforeTheOrbBegins() {
        let panelWidth = ScreenHelper.panelWidth
        let contentTrailingEdge = panelWidth
            - NotchPanelMetrics.contentHorizontalPadding
            - NotchPanelMetrics.contentTrailingClearance
        let orbLeadingEdge = panelWidth
            - NotchPanelMetrics.orbTrailingPadding
            - NotchPanelMetrics.orbDiameter

        XCTAssertLessThan(contentTrailingEdge, orbLeadingEdge)
    }

    func test_orbIconFitsInsideItsCircle() {
        XCTAssertLessThan(NotchPanelMetrics.orbIconSize, NotchPanelMetrics.orbDiameter)
    }

    // The Join button shares the ears with the orb, never the content: below it
    // sits the title, whose accents reach the very top of its row.
    func test_joinButton_endsAboveTheContent_whateverTheNotchHeight() {
        for notchHeight in [CGFloat(32), 34, 38, 44] {
            let inset = NotchPanelMetrics.contentTopInset(notchHeight: notchHeight, topBleed: 2)
            let top = NotchPanelMetrics.joinTopPadding(contentTopInset: inset)

            XCTAssertLessThanOrEqual(top + NotchPanelMetrics.joinButtonHeight, inset, "\(notchHeight)pt")
            XCTAssertGreaterThan(top, 2, "\(notchHeight)pt: starts above the screen")
        }
    }

    func test_joinButton_sitsOnTheOrbsLine_whenTheNotchLeavesRoom() {
        let inset = NotchPanelMetrics.contentTopInset(notchHeight: 38, topBleed: 2)
        let joinCentre = NotchPanelMetrics.joinTopPadding(contentTopInset: inset) + NotchPanelMetrics.joinButtonHeight / 2
        let orbCentre = NotchPanelMetrics.orbTopPadding + NotchPanelMetrics.orbDiameter / 2

        XCTAssertEqual(joinCentre, orbCentre, accuracy: 0.001)
    }

    func test_joinButton_stopsBeforeTheNotch() {
        let panelWidth = ScreenHelper.panelWidth
        for notchWidth in [CGFloat(185), 200, 230] {
            let trailingEdge = NotchPanelMetrics.joinLeadingPadding
                + NotchPanelMetrics.joinMaximumWidth(panelWidth: panelWidth, notchWidth: notchWidth)
            let notchLeadingEdge = (panelWidth - notchWidth) / 2

            XCTAssertEqual(notchLeadingEdge - trailingEdge, NotchPanelMetrics.orbClearanceGap, accuracy: 0.001)
        }
    }

    // The window starts `topBleed` above the screen, so the notch's lower edge is
    // that much further down the window than the notch height alone says. The
    // resting progress line used to ignore it and sat 2pt inside the notch.
    func test_notchBottomEdge_countsTheBleedAboveTheScreen() {
        XCTAssertEqual(NotchPanelMetrics.notchBottomEdge(notchHeight: 38, topBleed: 2), 40, accuracy: 0.001)
    }

    // Content used to start at a fixed 28pt: above the lower edge of any notch,
    // so the title and the first line of the layout were cut by it.
    func test_contentStartsBelowTheNotch_whateverItsHeight() {
        for notchHeight in [CGFloat(32), 34, 38, 44] {
            let inset = NotchPanelMetrics.contentTopInset(notchHeight: notchHeight, topBleed: 2)
            let notchBottom = NotchPanelMetrics.notchBottomEdge(notchHeight: notchHeight, topBleed: 2)

            XCTAssertGreaterThanOrEqual(inset - notchBottom, NotchPanelMetrics.notchContentGap, "\(notchHeight)pt")
        }
    }

    // A taller notch grows the window, not the layout inside it: the content
    // area keeps its size, so nothing is squeezed on a notch that is taller.
    func test_panelHeight_keepsTheContentAreaConstant() {
        for notchHeight in [CGFloat(32), 38, 44] {
            let height = NotchPanelMetrics.panelHeight(notchHeight: notchHeight, topBleed: 2)
            let inset = NotchPanelMetrics.contentTopInset(notchHeight: notchHeight, topBleed: 2)

            XCTAssertEqual(height - inset, NotchPanelMetrics.contentAreaHeight, accuracy: 0.001, "\(notchHeight)pt")
        }
    }

    func test_panelHeight_growsWithTheNotch() {
        XCTAssertGreaterThan(
            NotchPanelMetrics.panelHeight(notchHeight: 38, topBleed: 2),
            NotchPanelMetrics.panelHeight(notchHeight: 32, topBleed: 2)
        )
    }

    // The stroke is centred half a line width outside the notch, flares included,
    // so the notch (which displays nothing) hides none of it.
    func test_notchOutlineSize_wrapsTheNotchWithTheStroke() {
        let size = NotchPanelMetrics.notchOutlineSize(notchSize: CGSize(width: 185, height: 32), lineWidth: 3)

        XCTAssertEqual(
            size.width,
            185 - 2 * NotchPanelMetrics.notchOutlineSideInset + 3 + 2 * NotchPanelMetrics.notchOutlineTopRadius,
            accuracy: 0.001
        )
        XCTAssertEqual(size.height, 32 + 1.5, accuracy: 0.001)
    }
}
