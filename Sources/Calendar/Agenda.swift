import Foundation
import SwiftUI

/// What is left of today across the tracked calendars, as the menu-bar window
/// lists it.
struct Agenda: Equatable {
    struct Item: Equatable {
        let title: String
        /// `09:00 – 10:00`, or "All day".
        let timeLabel: String
        let color: Color
        let isRunning: Bool
        var joinURL: URL?
    }

    var items: [Item]
    /// Events left out past `AgendaBuilder.maximumItems`.
    var hiddenCount = 0
}

enum AgendaBuilder {
    /// Past this the window outgrows what a laptop screen leaves under the menu
    /// bar; the rest is counted instead.
    static let maximumItems = 8

    /// The tracked all-day events covering now come first, then every timed
    /// event still running or starting before midnight, in start order.
    /// Finished events are gone: the list answers "what is left?".
    static func agenda(
        events: [CalendarEvent],
        allDayEvents: [CalendarEvent] = [],
        selectedCalendarIDs: Set<String>,
        now: Date,
        calendar: Calendar,
        locale: Locale = .current
    ) -> Agenda {
        let endOfToday = SnapshotBuilder.startOfDay(daysAfter: 1, now, calendar: calendar)

        let allDay = allDayEvents
            .filter { selectedCalendarIDs.contains($0.calendarIdentifier) }
            .filter { $0.startDate <= now && $0.endDate > now && !$0.title.isEmpty }
            .map { event in
                Agenda.Item(
                    title: event.title,
                    timeLabel: Localized.string("All day", locale: locale),
                    color: event.color,
                    isRunning: false
                )
            }

        let timed = events
            .filter { selectedCalendarIDs.contains($0.calendarIdentifier) }
            .filter { $0.endDate > now && $0.startDate < endOfToday }
            .sorted { $0.startDate < $1.startDate }
            .map { item(for: $0, now: now, calendar: calendar, locale: locale) }

        let all = allDay + timed
        return Agenda(
            items: Array(all.prefix(maximumItems)),
            hiddenCount: max(all.count - maximumItems, 0)
        )
    }

    private static func item(for event: CalendarEvent, now: Date, calendar: Calendar, locale: Locale) -> Agenda.Item {
        let isRunning = event.startDate <= now
        let start = SnapshotBuilder.formattedTime(event.startDate, calendar: calendar, locale: locale)
        let end = SnapshotBuilder.formattedTime(event.endDate, calendar: calendar, locale: locale)
        let title: String
        if !event.title.isEmpty {
            title = event.title
        } else if isRunning {
            title = Localized.string("Current Meeting", locale: locale)
        } else {
            title = Localized.string("Upcoming Meeting", locale: locale)
        }

        return Agenda.Item(
            title: title,
            timeLabel: "\(start) – \(end)",
            color: event.color,
            isRunning: isRunning,
            joinURL: event.joinURL
        )
    }
}
