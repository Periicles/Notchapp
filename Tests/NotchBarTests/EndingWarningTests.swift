@testable import NotchBar
import SwiftUI
import XCTest

final class EndingWarningTests: XCTestCase {
    private let now = Date(timeIntervalSinceReferenceDate: 800_000_000)

    private func tint(remaining: TimeInterval, duration: TimeInterval = 3600) -> Color {
        let event = Fixtures.event(start: remaining - duration, duration: duration, relativeTo: now)
        return SnapshotBuilder.computeSnapshot(
            events: [event],
            selectedCalendarIDs: [Fixtures.calendarID],
            now: now,
            calendar: .current
        ).tint
    }

    func test_theCalendarColour_isKept_untilFiveMinutesRemain() {
        XCTAssertEqual(tint(remaining: 301), .blue)
    }

    func test_theTint_turnsOrange_forTheLastFiveMinutes() {
        XCTAssertEqual(tint(remaining: 300), .orange)
        XCTAssertEqual(tint(remaining: 61), .orange)
    }

    func test_theTint_turnsRed_forTheLastMinute() {
        XCTAssertEqual(tint(remaining: 60), .red)
        XCTAssertEqual(tint(remaining: 1), .red)
    }

    /// Otherwise it would warn from its first second to its last.
    func test_anEventNoLongerThanTheWarning_keepsItsColour() {
        XCTAssertEqual(tint(remaining: 30, duration: 300), .blue)
    }

    func test_aBreakEnding_staysNeutral() {
        let before = Fixtures.event(title: "Before", start: -3600, duration: 1800, relativeTo: now)
        let after = Fixtures.event(title: "After", start: 400, duration: 1800, relativeTo: now)

        let snapshot = SnapshotBuilder.computeSnapshot(
            events: [before, after],
            selectedCalendarIDs: [Fixtures.calendarID],
            now: now,
            calendar: .current
        )

        XCTAssertEqual(snapshot.state, .onBreak)
        XCTAssertEqual(snapshot.tint, .gray)
    }
}
