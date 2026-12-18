@testable import NotchBar
import SwiftUI
import XCTest

final class AgendaBuilderTests: XCTestCase {
    private let calendarID = "test-cal"
    private let english = Locale(identifier: "en_GB")
    /// 06:13 UTC: the rest of the day runs to midnight, 17 hours on.
    private let now = Date(timeIntervalSinceReferenceDate: 800_000_000)
    private let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        return calendar
    }()

    private func event(
        _ title: String,
        start: TimeInterval,
        duration: TimeInterval,
        calendarID: String? = nil,
        joinURL: URL? = nil
    ) -> CalendarEvent {
        CalendarEvent(
            identifier: title,
            title: title,
            startDate: now.addingTimeInterval(start),
            endDate: now.addingTimeInterval(start + duration),
            calendarIdentifier: calendarID ?? self.calendarID,
            color: .blue,
            joinURL: joinURL
        )
    }

    private func allDay(_ title: String, calendarID: String? = nil) -> CalendarEvent {
        let start = calendar.startOfDay(for: now)
        return CalendarEvent(
            identifier: "all-day-\(title)",
            title: title,
            startDate: start,
            endDate: calendar.date(byAdding: .day, value: 1, to: start)!,
            calendarIdentifier: calendarID ?? self.calendarID,
            color: .green
        )
    }

    private func agenda(
        _ events: [CalendarEvent],
        allDay: [CalendarEvent] = [],
        selected: Set<String>? = nil
    ) -> Agenda {
        AgendaBuilder.agenda(
            events: events,
            allDayEvents: allDay,
            selectedCalendarIDs: selected ?? [calendarID],
            now: now,
            calendar: calendar,
            locale: english
        )
    }

    // MARK: - What is left of today

    func test_agenda_listsTheRunningEventAndTheRestOfToday_inStartOrder() {
        let items = agenda([
            event("Later", start: 3 * 3600, duration: 3600),
            event("Running", start: -600, duration: 1800),
            event("Soon", start: 1800, duration: 1800),
        ]).items

        XCTAssertEqual(items.map(\.title), ["Running", "Soon", "Later"])
        XCTAssertEqual(items.map(\.isRunning), [true, false, false])
    }

    func test_agenda_dropsFinishedEvents_andEventsAfterMidnight() {
        let items = agenda([
            event("Finished", start: -3600, duration: 1800),
            event("Tomorrow", start: 20 * 3600, duration: 3600),
            event("Tonight", start: 15 * 3600, duration: 3600),
        ]).items

        XCTAssertEqual(items.map(\.title), ["Tonight"])
    }

    func test_agenda_keepsAnEventRunningPastMidnight() {
        let items = agenda([event("Night shift", start: 17 * 3600, duration: 4 * 3600)]).items

        XCTAssertEqual(items.map(\.title), ["Night shift"])
    }

    func test_agenda_ignoresUntrackedCalendars() {
        let items = agenda([
            event("Mine", start: 1800, duration: 1800),
            event("Theirs", start: 1800, duration: 1800, calendarID: "other-cal"),
        ]).items

        XCTAssertEqual(items.map(\.title), ["Mine"])
    }

    func test_agenda_isEmpty_whenNothingIsLeft() {
        XCTAssertEqual(agenda([event("Finished", start: -3600, duration: 1800)]), Agenda(items: []))
    }

    // MARK: - All-day events

    func test_agenda_putsTodaysAllDayEventsFirst() {
        let items = agenda(
            [event("Standup", start: 1800, duration: 900)],
            allDay: [allDay("Holiday"), allDay(""), allDay("Elsewhere", calendarID: "other-cal")]
        ).items

        XCTAssertEqual(items.map(\.title), ["Holiday", "Standup"])
        XCTAssertEqual(items.first?.timeLabel, "All day")
        XCTAssertEqual(items.first?.isRunning, false)
    }

    // MARK: - Rows

    func test_item_namesTheTimeRange() {
        // 07:00 to 08:30 UTC. The times themselves are the system's to format.
        let start = calendar.date(bySettingHour: 7, minute: 0, second: 0, of: now)!
        let end = start.addingTimeInterval(5400)
        let expected = [start, end]
            .map { SnapshotBuilder.formattedTime($0, calendar: calendar, locale: english) }
            .joined(separator: " – ")

        let item = agenda([event("Review", start: start.timeIntervalSince(now), duration: 5400)]).items.first

        XCTAssertEqual(item?.timeLabel, expected)
        XCTAssertTrue(expected.contains("30"), expected)
    }

    func test_item_carriesTheMeetingLink() {
        let link = URL(string: "https://meet.google.com/abc-defg-hij")!

        let items = agenda([
            event("With link", start: 1800, duration: 1800, joinURL: link),
            event("Without", start: 3600, duration: 1800),
        ]).items

        XCTAssertEqual(items.map(\.joinURL), [link, nil])
    }

    func test_item_namesAnUntitledEvent() {
        let items = agenda([
            event("", start: -600, duration: 1800),
            event("", start: 3600, duration: 1800),
        ]).items

        XCTAssertEqual(items.map(\.title), ["Current Meeting", "Upcoming Meeting"])
    }

    // MARK: - Length

    func test_agenda_countsWhatItLeavesOut() {
        let events = (0..<11).map { event("Event \($0)", start: TimeInterval($0 + 1) * 1800, duration: 1200) }

        let result = agenda(events)

        XCTAssertEqual(result.items.count, AgendaBuilder.maximumItems)
        XCTAssertEqual(result.items.first?.title, "Event 0")
        XCTAssertEqual(result.hiddenCount, 3)
    }
}
