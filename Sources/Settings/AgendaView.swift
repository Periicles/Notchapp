import AppKit
import SwiftUI

/// The top of the menu-bar window: what is left of today, with a Join button on
/// every event that has a meeting link — the way to see the day and to join a
/// meeting without hovering the notch. Off until turned on in the settings
/// below, and shown only once there are calendars to read; until then the
/// settings say what is missing.
struct AgendaView: View {
    @ObservedObject var calendarManager: CalendarManager
    @ObservedObject var preferences: Preferences

    private var trackedIdentifiers: Set<String> {
        Preferences.trackedIdentifiers(
            selected: preferences.selectedCalendarIdentifiers,
            available: calendarManager.availableCalendars.map(\.calendarIdentifier)
        )
    }

    var body: some View {
        if preferences.showsTodayAgenda,
           calendarManager.authorizationState == .granted,
           !trackedIdentifiers.isEmpty {
            VStack(alignment: .leading, spacing: 12) {
                // Redrawn on its own while the window is open, so an event that
                // ends leaves the list without waiting for the next poll.
                TimelineView(.periodic(from: .now, by: 30)) { context in
                    AgendaList(
                        agenda: AgendaBuilder.agenda(
                            events: calendarManager.events,
                            allDayEvents: calendarManager.allDayEvents,
                            selectedCalendarIDs: trackedIdentifiers,
                            now: context.date,
                            calendar: .current
                        )
                    )
                }

                Divider()
            }
            .padding([.horizontal, .top], 14)
            .frame(width: 320, alignment: .leading)
        }
    }
}

struct AgendaList: View {
    let agenda: Agenda

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Today", bundle: Localized.resources)
                .font(.subheadline.weight(.semibold))

            if agenda.items.isEmpty {
                Text("Nothing left today", bundle: Localized.resources)
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
            }

            ForEach(Array(agenda.items.enumerated()), id: \.offset) { _, item in
                AgendaRow(item: item)
            }

            if agenda.hiddenCount > 0 {
                Text("+\(agenda.hiddenCount) more", bundle: Localized.resources)
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
            }
        }
    }
}

/// Title flush left so every title starts at the same x, whatever the length
/// of the time beside it (`9:00 AM – 10:30 AM` against `All day`).
private struct AgendaRow: View {
    let item: Agenda.Item

    var body: some View {
        HStack(spacing: 8) {
            Circle()
                .fill(item.color)
                .frame(width: 8, height: 8)

            Text(item.title)
                .font(.system(size: 12, weight: item.isRunning ? .semibold : .regular))
                .lineLimit(1)
                .frame(maxWidth: .infinity, alignment: .leading)

            Text(item.timeLabel)
                .font(.system(size: 11))
                .monospacedDigit()
                .foregroundStyle(.secondary)
                .fixedSize()

            if let joinURL = item.joinURL {
                Button {
                    NSWorkspace.shared.open(joinURL)
                } label: {
                    Text("Join", bundle: Localized.resources)
                }
                .controlSize(.small)
            }
        }
        .frame(minHeight: 20)
    }
}
