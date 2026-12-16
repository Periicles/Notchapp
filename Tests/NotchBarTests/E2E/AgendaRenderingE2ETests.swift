@testable import NotchBar
import SwiftUI
import XCTest

@MainActor
final class AgendaRenderingE2ETests: XCTestCase {
    private var owned: [AnyObject] = []
    private let size = CGSize(width: 320, height: 300)

    private func render(
        state: CalendarManager.AuthorizationState = .granted,
        selected: Set<String> = [Fixtures.calendarID],
        isOn: Bool = true,
        events: [CalendarEvent]
    ) throws -> RenderedImage {
        let manager = Fixtures.calendarManager(state: state, events: events)
        let preferences = Fixtures.preferences(selected: selected)
        preferences.showsTodayAgenda = isOn
        owned.append(contentsOf: [manager, preferences] as [AnyObject])

        // On a clear backdrop: with nothing to show the view itself is empty,
        // and the image must still come out — blank — rather than not at all.
        let view = ZStack(alignment: .top) {
            Color.clear
            AgendaView(calendarManager: manager, preferences: preferences)
        }
        return try XCTUnwrap(RenderedImage(view, size: size))
    }

    private var today: [CalendarEvent] {
        [
            Fixtures.event(title: "Design review", start: -600, duration: 1800),
            Fixtures.event(title: "Standup", start: 1200, duration: 900, joinURL: URL(string: "https://zoom.us/j/1")),
        ]
    }

    func test_agenda_listsTheEventsLeftToday() throws {
        let withEvents = try render(events: today)
        let empty = try render(events: [])

        XCTAssertTrue(empty.hasInk(inRows: 0..<empty.height), "the empty state still says so")
        XCTAssertGreaterThan(
            try XCTUnwrap(withEvents.lastInkRow),
            try XCTUnwrap(empty.lastInkRow),
            "each event adds a row"
        )
    }

    func test_agenda_drawsNothing_withoutCalendarAccess() throws {
        for state in [CalendarManager.AuthorizationState.denied, .insufficient, .unknown] {
            let image = try render(state: state, events: today)

            XCTAssertFalse(image.hasInk(inRows: 0..<image.height), "\(state)")
        }
    }

    // Off by default: a full day makes the menu-bar window much taller.
    func test_agenda_drawsNothing_untilTurnedOn() throws {
        let image = try render(isOn: false, events: today)

        XCTAssertFalse(image.hasInk(inRows: 0..<image.height))
    }

    func test_agenda_drawsNothing_withoutATrackedCalendar() throws {
        let image = try render(selected: [], events: today)

        XCTAssertFalse(image.hasInk(inRows: 0..<image.height))
    }

    func test_agendaList_countsTheEventsItLeavesOut() throws {
        let item = Agenda.Item(title: "Event", timeLabel: "09:00 – 10:00", color: .blue, isRunning: false)
        let full = Agenda(items: Array(repeating: item, count: 2), hiddenCount: 0)
        let truncated = Agenda(items: Array(repeating: item, count: 2), hiddenCount: 3)

        let plain = try XCTUnwrap(RenderedImage(AgendaList(agenda: full), size: size))
        let counted = try XCTUnwrap(RenderedImage(AgendaList(agenda: truncated), size: size))

        XCTAssertGreaterThan(try XCTUnwrap(counted.lastInkRow), try XCTUnwrap(plain.lastInkRow))
    }
}
