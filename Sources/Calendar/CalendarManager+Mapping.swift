import AppKit
import EventKit
import SwiftUI

/// What is asked of EventKit and how its answer becomes plain values.
extension CalendarManager {
    /// The look-back has to cover the longest event that can still be running:
    /// an 8-hour reach missed a workshop or a shift that started this morning
    /// and left the notch showing the *next* event instead of the current one.
    nonisolated static func fetchWindow(around now: Date) -> (start: Date, end: Date) {
        (start: now.addingTimeInterval(-24 * 3600), end: now.addingTimeInterval(7 * 86400))
    }

    static func makeEvent(from event: EKEvent) -> CalendarEvent {
        CalendarEvent(
            identifier: event.eventIdentifier ?? "",
            title: event.title ?? "",
            startDate: event.startDate,
            endDate: event.endDate,
            calendarIdentifier: event.calendar.calendarIdentifier,
            color: Color(nsColor: NSColor(cgColor: event.calendar.cgColor) ?? .controlAccentColor),
            joinURL: MeetingLinkDetector.detect(url: event.url, location: event.location, notes: event.notes)
        )
    }
}
