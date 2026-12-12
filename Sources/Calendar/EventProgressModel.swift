import Foundation
import SwiftUI

struct EventProgressSnapshot: Equatable {
    enum State: Equatable {
        case inProgress
        case onBreak
        case startingSoon
        case upcomingToday
        case upcomingLater
        case emptyToday
        case noCalendar
        case accessRevoked
    }

    let title: String
    let progress: Double
    let startTimeLabel: String
    let endTimeLabel: String
    let elapsedLabel: String
    let remainingLabel: String
    let statusLabel: String
    let secondaryMessage: String?
    let tint: Color
    let state: State
    var joinURL: URL?
    /// Raw seconds left on the running event — the unformatted datum callers that
    /// need their own presentation (the menu-bar countdown) build from. `nil`
    /// whenever no event is in progress.
    var remainingSeconds: Int?
    /// Raw seconds before the next tracked event starts, when it starts today
    /// and nothing — no event, no break — is running before it.
    var secondsUntilStart: Int?
    /// Other tracked events running at the same time as the one shown.
    var concurrentEventCount = 0
    /// The tracked event after the current one or the break, when it starts
    /// later today.
    var nextEvent: NextEvent?
    /// Tracked all-day events covering now, for the states whose layout has room
    /// to name them. `nil` while an event or a break is running.
    var allDayMessage: String?

    /// Kept in parts so the panel can shorten the title and never the time.
    struct NextEvent: Equatable {
        let title: String
        let startTimeLabel: String
    }

    static func noCalendar(locale: Locale = .current) -> EventProgressSnapshot {
        EventProgressSnapshot(
            title: "",
            progress: 0,
            startTimeLabel: "",
            endTimeLabel: "",
            elapsedLabel: "",
            remainingLabel: "",
            statusLabel: "",
            secondaryMessage: Localized.string("Pick a calendar in Settings", locale: locale),
            tint: Color.secondary.opacity(0.35),
            state: .noCalendar
        )
    }

    /// `allDayTitles`: tracked all-day events covering now. They never take the
    /// panel over, but without them a day off reads as "no event today".
    static func emptyToday(locale: Locale = .current, allDayTitles: [String] = []) -> EventProgressSnapshot {
        let message = allDayMessage(for: allDayTitles, locale: locale)
            ?? Localized.string("No event today", locale: locale)

        return EventProgressSnapshot(
            title: "",
            progress: 0,
            startTimeLabel: "",
            endTimeLabel: "",
            elapsedLabel: "",
            remainingLabel: "",
            statusLabel: "",
            secondaryMessage: message,
            tint: Color.secondary.opacity(0.35),
            state: .emptyToday
        )
    }

    /// `All day: <title>`, with `+N` for the ones it does not name.
    static func allDayMessage(for titles: [String], locale: Locale = .current) -> String? {
        guard let first = titles.first else { return nil }
        let extra = titles.count - 1
        let joined = extra > 0 ? "\(first) +\(extra)" : first
        return Localized.string("All day: \(joined)", locale: locale)
    }

    static func accessRevoked(locale: Locale = .current) -> EventProgressSnapshot {
        EventProgressSnapshot(
            title: "",
            progress: 0,
            startTimeLabel: "",
            endTimeLabel: "",
            elapsedLabel: "",
            remainingLabel: "",
            statusLabel: "",
            secondaryMessage: Localized.string("Calendar access is off — re-enable in Settings", locale: locale),
            tint: Color.secondary.opacity(0.35),
            state: .accessRevoked
        )
    }
}

@MainActor
final class EventProgressModel: ObservableObject {
    @Published private(set) var snapshot: EventProgressSnapshot = .noCalendar()
    @Published private(set) var isHoverVisible = false

    private var timerTask: Task<Void, Never>?
    private var idleTask: Task<Void, Never>?
    private weak var calendarManager: CalendarManager?
    private weak var preferences: Preferences?

    /// Compact countdown for the menu bar — the only surface that shows anything
    /// while the panel is closed. `nil` hides it entirely.
    /// Fraction of the at-rest line to fill, or `nil` when it is off or there is
    /// nothing running.
    var restingProgress: Double? {
        RestingProgressLine.progress(for: snapshot, enabled: preferences?.showsRestingProgressLine ?? false)
    }

    var menuBarText: String? {
        MenuBarLabel.text(
            for: snapshot,
            enabled: preferences?.showsMenuBarCountdown ?? false,
            includesNextEvent: preferences?.showsCountdownToNextEvent ?? false
        )
    }

    deinit {
        timerTask?.cancel()
        idleTask?.cancel()
    }

    func bind(to calendarManager: CalendarManager, preferences: Preferences) {
        self.calendarManager = calendarManager
        self.preferences = preferences
        refreshSnapshot()
        syncIdleRefresh()
    }

    /// Start or stop the at-rest tick after anything that could change whether
    /// the menu-bar countdown is displayed.
    func syncIdleRefresh() {
        idleTask?.cancel()
        idleTask = nil

        let needsIdleTick = preferences?.showsMenuBarCountdown == true
            || preferences?.showsRestingProgressLine == true
        guard !isHoverVisible, needsIdleTick else { return }

        // Matches CalendarManager's polling cadence: the label can never be more
        // than one calendar poll behind, and it rounds to the minute anyway.
        idleTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(30))
                guard let self else { return }
                self.refreshSnapshot()
            }
        }
    }

    /// The live 1s tick only runs while the panel is open. At rest the notch shows
    /// nothing from the snapshot, so recomputing it every second is wasted work.
    func setHoverVisible(_ visible: Bool) {
        guard visible != isHoverVisible else { return }
        isHoverVisible = visible
        Log.panel.debug("Panel \(visible ? "opened" : "closed", privacy: .public)")

        if visible {
            reconcileAuthorization()
            refreshSnapshot()
            startTicking()
        } else {
            stopTicking()
        }
        syncIdleRefresh()
    }

    func refreshSnapshot() {
        guard let calendarManager else {
            updateSnapshot(.noCalendar())
            return
        }

        switch calendarManager.authorizationState {
        case .denied, .insufficient:
            updateSnapshot(.accessRevoked())
        case .unknown, .granted:
            updateSnapshot(
                calendarManager.currentSnapshot(
                    selectedCalendarIDs: preferences?.selectedCalendarIdentifiers ?? []
                )
            )
        }
    }

    private func updateSnapshot(_ newSnapshot: EventProgressSnapshot) {
        guard newSnapshot != snapshot else { return }
        if newSnapshot.state != snapshot.state || newSnapshot.title != snapshot.title {
            // The one line that says what the panel is actually showing, so a
            // report of "it shows the wrong event" is diagnosable after the fact.
            Log.panel.debug("Snapshot: \(String(describing: newSnapshot.state), privacy: .public)")
        }
        snapshot = newSnapshot
    }

    /// On panel open, reconcile our cached authorization with the system's, in
    /// both directions: access granted after launch, or revoked while running.
    /// Cheap — the status read is synchronous and work is spawned only on a real change.
    private func reconcileAuthorization() {
        guard let calendarManager, let preferences,
              calendarManager.authorizationStatusChanged() else { return }
        Task { [weak self] in
            await calendarManager.reevaluateAuthorizationIfNeeded(using: preferences)
            self?.refreshSnapshot()
        }
    }

    private func startTicking() {
        timerTask?.cancel()
        timerTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(1))
                self?.refreshSnapshot()
            }
        }
    }

    private func stopTicking() {
        timerTask?.cancel()
        timerTask = nil
    }
}
