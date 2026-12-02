import AppKit
@preconcurrency import EventKit
import Foundation
import SwiftUI

@MainActor
final class CalendarManager: ObservableObject {
    enum AuthorizationState: Equatable {
        case unknown
        case granted
        case insufficient   // write-only access: cannot read events
        case denied
    }

    private let store: EKEventStore
    private let currentAuthorizationStatus: () -> EKAuthorizationStatus
    private var refreshTask: Task<Void, Never>?
    // nonisolated(unsafe): only written/read on MainActor; nonisolated so deinit
    // can hand the tokens back. Block-based observers are NOT removed by
    // removeObserver(self) — only the token they returned can unregister them.
    nonisolated(unsafe) private var observerTokens: [NSObjectProtocol] = []

    @Published private(set) var authorizationState: AuthorizationState = .unknown
    @Published private(set) var availableCalendars: [EKCalendar] = []
    /// The whole fetch window as plain values, sorted by start date. Kept in full
    /// rather than narrowed to current/next at fetch time: the snapshot resolves
    /// "what is running now" against a live `now`, so a truncated list goes stale
    /// between polls as soon as one event ends and the following one starts.
    @Published private(set) var events: [CalendarEvent] = []
    /// All-day events of the same window, kept apart: they never drive the panel
    /// or notifications, they only keep the empty state from lying.
    @Published private(set) var allDayEvents: [CalendarEvent] = []

    /// The seed state and the status reader exist so the layers above can be
    /// tested without a calendar database or a permission prompt; the app uses
    /// the defaults.
    init(
        store: EKEventStore = EKEventStore(),
        authorizationStatus: @escaping () -> EKAuthorizationStatus = { EKEventStore.authorizationStatus(for: .event) },
        authorizationState: AuthorizationState = .unknown,
        availableCalendars: [EKCalendar] = [],
        events: [CalendarEvent] = [],
        allDayEvents: [CalendarEvent] = []
    ) {
        self.store = store
        self.currentAuthorizationStatus = authorizationStatus
        self.authorizationState = authorizationState
        self.availableCalendars = availableCalendars
        self.events = events
        self.allDayEvents = allDayEvents
    }

    deinit {
        refreshTask?.cancel()
        for token in observerTokens {
            NotificationCenter.default.removeObserver(token)
            NSWorkspace.shared.notificationCenter.removeObserver(token)
        }
    }

    func bootstrap(using preferences: Preferences) async {
        installStoreObserver(preferences: preferences)
        installSleepObservers(preferences: preferences)

        let requested = await requestAccessIfNeeded()
        // A store-change notification during the await may have already run recovery.
        guard authorizationState != .granted else { return }
        authorizationState = requested
        Log.calendar.info("Bootstrap authorization: \(String(describing: self.authorizationState), privacy: .public)")
        guard authorizationState == .granted else { return }

        availableCalendars = store.calendars(for: .event)
        preferences.ensureDefaultSelection(using: availableCalendars, store: store)
        await refreshEvents(using: preferences)
        startPolling(preferences: preferences)
    }

    /// Cheap synchronous check used on the hover path: has the OS authorization
    /// status diverged from our cached state, in either direction?
    func authorizationStatusChanged() -> Bool {
        Self.mapAuthorizationStatus(currentAuthorizationStatus()) != authorizationState
    }

    /// Reconcile the cached authorization with the system's. Handles both a grant
    /// after launch (loads calendars, starts polling) and a revocation while running
    /// (stops polling, clears events so the notch shows the access-off state).
    ///
    /// Returns `true` when it performed the granted reload (calendars + events),
    /// so a caller reacting to the same trigger can skip re-fetching.
    @discardableResult
    func reevaluateAuthorizationIfNeeded(using preferences: Preferences) async -> Bool {
        let latest = Self.mapAuthorizationStatus(currentAuthorizationStatus())
        guard latest != authorizationState else { return false }

        let wasGranted = authorizationState == .granted
        authorizationState = latest
        Log.calendar.info("Authorization changed: \(String(describing: latest), privacy: .public)")

        switch latest {
        case .granted:
            availableCalendars = store.calendars(for: .event)
            preferences.ensureDefaultSelection(using: availableCalendars, store: store)
            await refreshEvents(using: preferences)
            startPolling(preferences: preferences)
            return true
        case .denied, .insufficient:
            if wasGranted {
                stopPollingAndClearEvents()
            }
            return false
        case .unknown:
            return false
        }
    }

    func refreshEvents(using preferences: Preferences) async {
        guard authorizationState == .granted else {
            Log.calendar.debug("Refresh skipped: access not granted")
            return
        }

        // Re-read the list every time rather than trusting the one loaded at
        // bootstrap: an account still syncing at launch leaves it short, and
        // until this reads it again the app polls events of calendars it cannot
        // see — silently showing the wrong "next" event. The stored selection
        // is never pruned, so a calendar missing for one cycle stays selected.
        availableCalendars = store.calendars(for: .event)

        let calendars = selectedCalendars(using: preferences)
        guard !calendars.isEmpty else {
            events = []
            allDayEvents = []
            Log.calendar.debug("Refresh: no calendar tracked")
            return
        }

        let window = Self.fetchWindow(around: Date())
        let predicate = store.predicateForEvents(
            withStart: window.start,
            end: window.end,
            calendars: calendars
        )

        // Declined invitations are dropped here, so neither the panel nor the
        // notifications ever see them.
        let fetched = store.events(matching: predicate)
            .filter { !Attendance.userDeclined($0.attendees ?? []) }
            .sorted { $0.startDate < $1.startDate }
        events = fetched.filter { !$0.isAllDay }.map(Self.makeEvent)
        allDayEvents = fetched.filter(\.isAllDay).map(Self.makeEvent)
        Log.calendar.debug(
            """
            Refresh: \(self.events.count) events, \(self.allDayEvents.count) all-day, \
            from \(calendars.count)/\(self.availableCalendars.count) calendars
            """
        )
    }

    /// The look-back has to cover the longest event that can still be running:
    /// an 8-hour reach missed a workshop or a shift that started this morning
    /// and left the notch showing the *next* event instead of the current one.
    nonisolated static func fetchWindow(around now: Date) -> (start: Date, end: Date) {
        (start: now.addingTimeInterval(-24 * 3600), end: now.addingTimeInterval(7 * 86400))
    }

    private static func makeEvent(from event: EKEvent) -> CalendarEvent {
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

    func selectedCalendars(using preferences: Preferences) -> [EKCalendar] {
        availableCalendars.filter { preferences.selectedCalendarIdentifiers.contains($0.calendarIdentifier) }
    }

    func currentSnapshot(selectedCalendarIDs: Set<String>, now: Date = .now) -> EventProgressSnapshot {
        SnapshotBuilder.computeSnapshot(
            events: events,
            allDayEvents: allDayEvents,
            selectedCalendarIDs: Preferences.trackedIdentifiers(
                selected: selectedCalendarIDs,
                available: availableCalendars.map(\.calendarIdentifier)
            ),
            now: now,
            calendar: .current
        )
    }

    private func startPolling(preferences: Preferences) {
        refreshTask?.cancel()
        Log.calendar.info("Polling started")
        refreshTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(30))
                guard let self else { return }
                await self.refreshEvents(using: preferences)
            }
        }
    }

    private func stopPollingAndClearEvents() {
        refreshTask?.cancel()
        refreshTask = nil
        events = []
        allDayEvents = []
        Log.calendar.info("Polling stopped: calendar access lost")
    }

    func handleStoreChanged(using preferences: Preferences) async {
        // A grant transition here already reloads calendars + events; only do the
        // data-change refresh below when authorization was steady (the common case).
        let reloadedOnGrant = await reevaluateAuthorizationIfNeeded(using: preferences)
        guard authorizationState == .granted, !reloadedOnGrant else { return }
        await refreshEvents(using: preferences)
    }

    private func installStoreObserver(preferences: Preferences) {
        let token = NotificationCenter.default.addObserver(
            forName: .EKEventStoreChanged,
            object: store,
            queue: .main
        ) { [weak self] _ in
            Task { await self?.handleStoreChanged(using: preferences) }
        }
        observerTokens.append(token)
    }

    /// Polling every 30s behind a sleeping display is work nobody can see. Pause
    /// it while the screens are off, and catch up in one refresh on wake.
    private func installSleepObservers(preferences: Preferences) {
        let center = NSWorkspace.shared.notificationCenter

        observerTokens.append(
            center.addObserver(
                forName: NSWorkspace.screensDidSleepNotification,
                object: nil,
                queue: .main
            ) { [weak self] _ in
                Task { @MainActor in self?.suspendPolling() }
            }
        )

        observerTokens.append(
            center.addObserver(
                forName: NSWorkspace.screensDidWakeNotification,
                object: nil,
                queue: .main
            ) { [weak self] _ in
                Task { @MainActor in
                    guard let self, self.authorizationState == .granted else { return }
                    await self.refreshEvents(using: preferences)
                    self.startPolling(preferences: preferences)
                }
            }
        )
    }

    private func suspendPolling() {
        guard refreshTask != nil else { return }
        refreshTask?.cancel()
        refreshTask = nil
        Log.calendar.debug("Polling paused: screens asleep")
    }

    static func mapAuthorizationStatus(_ status: EKAuthorizationStatus) -> AuthorizationState {
        switch status {
        case .fullAccess:
            return .granted
        case .writeOnly:
            return .insufficient
        case .denied, .restricted:
            return .denied
        case .notDetermined:
            return .unknown
        @unknown default:
            return .denied
        }
    }

    private func requestAccessIfNeeded() async -> AuthorizationState {
        let status = currentAuthorizationStatus()
        guard status == .notDetermined else {
            return Self.mapAuthorizationStatus(status)
        }
        do {
            let granted = try await store.requestFullAccessToEvents()
            return granted ? .granted : .denied
        } catch {
            Log.calendar.error("Full-access request failed: \(error.localizedDescription, privacy: .public)")
            return .denied
        }
    }
}
