import Foundation

struct PlannedNotification: Equatable {
    enum Kind: Equatable {
        case starting
        case ending
    }

    let identifier: String
    let kind: Kind
    let title: String
    let fireDate: Date
    /// How long before the boundary it fires, which is what the message says.
    let leadMinutes: Int
    /// The meeting link its Join button opens. Only a start carries one: by the
    /// time an event is about to end, joining it is no longer the point.
    var joinURL: URL?

    func displayTitle(locale: Locale = .current) -> String {
        title.isEmpty ? Localized.string("Upcoming Meeting", locale: locale) : title
    }

    func message(locale: Locale = .current) -> String {
        switch kind {
        case .starting:
            return Localized.string("Starts in \(leadMinutes) min", locale: locale)
        case .ending:
            return Localized.string("Ends in \(leadMinutes) min", locale: locale)
        }
    }
}

/// Turns the fetched window into the notifications that should be pending right
/// now. Pure: the caller hands it the events and the clock, and applies the
/// result wholesale to the notification centre.
enum NotificationPlanner {
    /// The lead times Settings offers, in minutes.
    static let leadTimeOptions = [1, 5, 10, 15]
    static let defaultLeadMinutes = 5
    /// The system caps pending local notifications at 64; staying well under it
    /// leaves room and keeps the batch to a horizon that actually matters.
    static let maxScheduled = 32

    static func plan(
        events: [CalendarEvent],
        selectedCalendarIDs: Set<String>,
        now: Date,
        leadMinutes: Int = defaultLeadMinutes
    ) -> [PlannedNotification] {
        events
            .filter { selectedCalendarIDs.contains($0.calendarIdentifier) }
            .flatMap { boundaries(for: $0, now: now, leadMinutes: leadMinutes) }
            .sorted { $0.fireDate < $1.fireDate }
            .prefix(maxScheduled)
            .map { $0 }
    }

    private static func boundaries(for event: CalendarEvent, now: Date, leadMinutes: Int) -> [PlannedNotification] {
        let leadTime = TimeInterval(leadMinutes * 60)
        var planned: [PlannedNotification] = []

        let startFire = event.startDate.addingTimeInterval(-leadTime)
        if startFire > now {
            planned.append(notification(for: event, kind: .starting, fireDate: startFire, leadMinutes: leadMinutes))
        }

        // An event no longer than the lead time would fire "ends in N min" at or
        // before its own start — noise on top of the start notification.
        let endFire = event.endDate.addingTimeInterval(-leadTime)
        if endFire > now, endFire > event.startDate {
            planned.append(notification(for: event, kind: .ending, fireDate: endFire, leadMinutes: leadMinutes))
        }

        return planned
    }

    private static func notification(
        for event: CalendarEvent,
        kind: PlannedNotification.Kind,
        fireDate: Date,
        leadMinutes: Int
    ) -> PlannedNotification {
        let occurrence = Int(event.startDate.timeIntervalSinceReferenceDate)
        let suffix = kind == .starting ? "starting" : "ending"

        return PlannedNotification(
            identifier: "\(event.identifier).\(occurrence).\(suffix)",
            kind: kind,
            title: event.title,
            fireDate: fireDate,
            leadMinutes: leadMinutes,
            joinURL: kind == .starting ? event.joinURL : nil
        )
    }
}
