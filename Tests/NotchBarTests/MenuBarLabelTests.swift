@testable import NotchBar
import SwiftUI
import XCTest

final class MenuBarLabelTests: XCTestCase {
    private let english = Locale(identifier: "en")

    private static func inProgressSnapshot(remainingSeconds: Int) -> EventProgressSnapshot {
        EventProgressSnapshot(
            title: "Standup",
            progress: 0.5,
            startTimeLabel: "10:00",
            endTimeLabel: "10:30",
            elapsedLabel: "00:15:00",
            remainingLabel: "00:15:00",
            statusLabel: "In progress",
            secondaryMessage: nil,
            tint: .blue,
            state: .inProgress,
            remainingSeconds: remainingSeconds
        )
    }

    private var utcCalendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        return calendar
    }

    /// 06:13 UTC on the reference day, so both events fall on the same day.
    func test_text_countsDownABreak() {
        let now = Date(timeIntervalSinceReferenceDate: 800_000_000)
        let snapshot = SnapshotBuilder.computeSnapshot(
            events: [
                CalendarEvent(identifier: "a", title: "A", startDate: now.addingTimeInterval(-3600),
                              endDate: now.addingTimeInterval(-600), calendarIdentifier: "c", color: .blue),
                CalendarEvent(identifier: "b", title: "B", startDate: now.addingTimeInterval(12 * 60),
                              endDate: now.addingTimeInterval(3600), calendarIdentifier: "c", color: .blue),
            ],
            selectedCalendarIDs: ["c"],
            now: now,
            calendar: utcCalendar,
            locale: english
        )

        XCTAssertEqual(snapshot.state, .onBreak)
        XCTAssertEqual(MenuBarLabel.text(for: snapshot, enabled: true, locale: english), "12 min")
    }

    // MARK: - Nothing to count down

    func test_text_isNil_whenNoRemainingSeconds() {
        XCTAssertNil(MenuBarLabel.text(remainingSeconds: nil, locale: english))
    }

    func test_text_isNil_whenRemainingIsZeroOrNegative() {
        XCTAssertNil(MenuBarLabel.text(remainingSeconds: 0, locale: english))
        XCTAssertNil(MenuBarLabel.text(remainingSeconds: -30, locale: english))
    }

    // MARK: - Under an hour: minutes, rounded up

    func test_text_roundsPartialMinuteUp_soItNeverReadsZero() {
        XCTAssertEqual(MenuBarLabel.text(remainingSeconds: 1, locale: english), "1 min")
        XCTAssertEqual(MenuBarLabel.text(remainingSeconds: 59, locale: english), "1 min")
        XCTAssertEqual(MenuBarLabel.text(remainingSeconds: 60, locale: english), "1 min")
        XCTAssertEqual(MenuBarLabel.text(remainingSeconds: 61, locale: english), "2 min")
    }

    func test_text_showsMinutes_underOneHour() {
        XCTAssertEqual(MenuBarLabel.text(remainingSeconds: 23 * 60, locale: english), "23 min")
        XCTAssertEqual(MenuBarLabel.text(remainingSeconds: 59 * 60, locale: english), "59 min")
    }

    // MARK: - One hour and over: padded hours notation

    func test_text_switchesToHoursNotation_atOneHour() {
        XCTAssertEqual(MenuBarLabel.text(remainingSeconds: 3600, locale: english), "1h00")
    }

    func test_text_rollsUpToTheNextHour_whenMinutesRoundTo60() {
        XCTAssertEqual(MenuBarLabel.text(remainingSeconds: 3599, locale: english), "1h00")
    }

    func test_text_padsMinutesToTwoDigits() {
        XCTAssertEqual(MenuBarLabel.text(remainingSeconds: 3660, locale: english), "1h01")
        XCTAssertEqual(MenuBarLabel.text(remainingSeconds: 2 * 3600 + 45 * 60, locale: english), "2h45")
    }

    // MARK: - Derivation from a snapshot

    func test_textForSnapshot_isNil_whenTheToggleIsOff() {
        let snapshot = Self.inProgressSnapshot(remainingSeconds: 900)

        XCTAssertNil(MenuBarLabel.text(for: snapshot, enabled: false, locale: english))
    }

    func test_textForSnapshot_countsDownTheRunningEvent() {
        let snapshot = Self.inProgressSnapshot(remainingSeconds: 900)

        XCTAssertEqual(MenuBarLabel.text(for: snapshot, enabled: true, locale: english), "15 min")
    }

    func test_textForSnapshot_isNil_whenNothingIsRunning() {
        XCTAssertNil(MenuBarLabel.text(for: .emptyToday(), enabled: true, locale: english))
        XCTAssertNil(MenuBarLabel.text(for: .accessRevoked(), enabled: true, locale: english))
    }

    // MARK: - French typography

    func test_text_usesFrenchSpacing_forHours() {
        let value = MenuBarLabel.text(remainingSeconds: 3660, locale: Locale(identifier: "fr"))
        XCTAssertEqual(value, "1 h 01")
    }

    func test_text_isIdenticalInFrench_forMinutes() {
        let value = MenuBarLabel.text(remainingSeconds: 23 * 60, locale: Locale(identifier: "fr"))
        XCTAssertEqual(value, "23 min")
    }

    // MARK: - Waiting for the next event

    private func snapshot(nextEventIn seconds: TimeInterval, after previousEnd: TimeInterval? = nil) -> EventProgressSnapshot {
        let now = Date(timeIntervalSinceReferenceDate: 800_000_000)
        var events = [
            CalendarEvent(identifier: "next", title: "Next", startDate: now.addingTimeInterval(seconds),
                          endDate: now.addingTimeInterval(seconds + 1800), calendarIdentifier: "c", color: .blue),
        ]
        if let previousEnd {
            events.append(CalendarEvent(identifier: "prev", title: "Prev", startDate: now.addingTimeInterval(previousEnd - 1800),
                                        endDate: now.addingTimeInterval(previousEnd), calendarIdentifier: "c", color: .blue))
        }
        return SnapshotBuilder.computeSnapshot(
            events: events,
            selectedCalendarIDs: ["c"],
            now: now,
            calendar: utcCalendar,
            locale: english
        )
    }

    func test_textForSnapshot_countsDownToTheNextEventLaterToday() {
        let later = snapshot(nextEventIn: 2 * 3600 + 5 * 60)
        let soon = snapshot(nextEventIn: 3 * 60)

        XCTAssertEqual(later.state, .upcomingToday)
        XCTAssertEqual(MenuBarLabel.text(for: later, enabled: true, includesNextEvent: true, locale: english), "in 2h05")
        XCTAssertEqual(soon.state, .startingSoon)
        XCTAssertEqual(MenuBarLabel.text(for: soon, enabled: true, includesNextEvent: true, locale: english), "in 3 min")
    }

    // The panel rounds its own wait down: rounding this one up had the menu bar
    // read "in 19 min" over a panel saying "in 18min".
    func test_textForSnapshot_roundsTheWaitDown_likeThePanel() {
        let later = snapshot(nextEventIn: 18 * 60 + 40)
        let soon = snapshot(nextEventIn: 4 * 60 + 30)

        XCTAssertEqual(later.secondaryMessage, "Next: Next in 18min")
        XCTAssertEqual(MenuBarLabel.text(for: later, enabled: true, includesNextEvent: true, locale: english), "in 18 min")
        XCTAssertEqual(soon.secondaryMessage, "Starts in 4m — Next")
        XCTAssertEqual(MenuBarLabel.text(for: soon, enabled: true, includesNextEvent: true, locale: english), "in 4 min")
    }

    func test_textForSnapshot_readsNow_inTheLastMinuteBeforeTheStart() {
        let imminent = snapshot(nextEventIn: 40)

        XCTAssertEqual(imminent.secondaryMessage, "Starts now — Next")
        XCTAssertEqual(MenuBarLabel.text(for: imminent, enabled: true, includesNextEvent: true, locale: english), "now")
        XCTAssertEqual(
            MenuBarLabel.text(for: imminent, enabled: true, includesNextEvent: true, locale: Locale(identifier: "fr")),
            "maintenant"
        )
    }

    func test_textForSnapshot_waitsForNothing_unlessAsked() {
        let later = snapshot(nextEventIn: 20 * 60)

        XCTAssertNil(MenuBarLabel.text(for: later, enabled: true, includesNextEvent: false, locale: english))
        XCTAssertNil(MenuBarLabel.text(for: later, enabled: false, includesNextEvent: true, locale: english))
    }

    func test_textForSnapshot_keepsCountingTheBreak_ratherThanTheWait() {
        let onBreak = snapshot(nextEventIn: 12 * 60, after: -600)

        XCTAssertEqual(onBreak.state, .onBreak)
        XCTAssertEqual(MenuBarLabel.text(for: onBreak, enabled: true, includesNextEvent: true, locale: english), "12 min")
    }

    func test_textForSnapshot_doesNotCountDownToTomorrow() {
        // 06:13 UTC: twenty hours on is tomorrow.
        let tomorrow = snapshot(nextEventIn: 20 * 3600)

        XCTAssertEqual(tomorrow.state, .upcomingLater)
        XCTAssertNil(MenuBarLabel.text(for: tomorrow, enabled: true, includesNextEvent: true, locale: english))
    }

    func test_textForSnapshot_readsTheWaitInFrench() {
        let later = snapshot(nextEventIn: 3600 + 5 * 60)

        XCTAssertEqual(
            MenuBarLabel.text(for: later, enabled: true, includesNextEvent: true, locale: Locale(identifier: "fr")),
            "dans 1 h 05"
        )
    }
}
