import Foundation
@preconcurrency import UserNotifications

/// The part of the system notification centre the notifier uses, so the sync
/// logic can run against a fake in tests.
protocol NotificationScheduling: Sendable {
    func authorizationStatus() async -> UNAuthorizationStatus
    func requestAuthorization() async throws -> Bool
    func removeAllPending()
    func add(_ request: UNNotificationRequest) async throws
}

/// `UNUserNotificationCenter.current()` needs a real application bundle: it
/// throws `bundleProxyForCurrentProcess is nil` otherwise, which is what
/// `swift run` gives you. The centre is therefore looked up on each call, and
/// `EventNotifier.isAvailable` keeps this from being reached without a bundle.
struct SystemNotificationScheduler: NotificationScheduling {
    private var center: UNUserNotificationCenter { .current() }

    func authorizationStatus() async -> UNAuthorizationStatus {
        await center.notificationSettings().authorizationStatus
    }

    func requestAuthorization() async throws -> Bool {
        try await center.requestAuthorization(options: [.alert, .sound])
    }

    func removeAllPending() {
        center.removeAllPendingNotificationRequests()
    }

    func add(_ request: UNNotificationRequest) async throws {
        try await center.add(request)
    }
}

/// Applies a `NotificationPlanner` plan to the system notification centre.
///
/// A plan that differs from the one already applied replaces the whole pending
/// set rather than being diffed against it: the batch is small, and a stale
/// "starts in 5 min" for a cancelled event is worse than a rewrite. An
/// unchanged plan, the usual outcome of the 30-second poll, touches nothing.
@MainActor
final class EventNotifier: ObservableObject {
    /// What the system last answered. Published so the settings panel can say
    /// so instead of leaving an ineffective toggle switched on.
    @Published private(set) var authorizationState: NotificationAuthorization.State = .undetermined

    private let scheduler: any NotificationScheduling
    private let isAvailable: Bool
    /// The plan the pending set currently mirrors. `nil` when unknown: at launch,
    /// after a wipe, or when part of a plan could not be scheduled.
    private var appliedPlan: [PlannedNotification]?
    private var latestSync: Task<Void, Never>?

    /// `isAvailable` defaults to "running as a real application bundle", the only
    /// place the system centre can be used.
    init(
        scheduler: any NotificationScheduling = SystemNotificationScheduler(),
        isAvailable: Bool = Bundle.main.bundleIdentifier != nil
    ) {
        self.scheduler = scheduler
        self.isAvailable = isAvailable
    }

    func sync(events: [CalendarEvent], preferences: Preferences, now: Date = .now) async {
        guard isAvailable else { return }

        // One at a time, in call order: a sync overtaking another that is still
        // adding would let it re-add what was just removed.
        let previous = latestSync
        let current = Task {
            await previous?.value
            await apply(events: events, preferences: preferences, now: now)
        }
        latestSync = current
        await current.value
    }

    private func apply(events: [CalendarEvent], preferences: Preferences, now: Date) async {
        guard preferences.notifiesBeforeEvents else {
            appliedPlan = nil
            scheduler.removeAllPending()
            authorizationState = NotificationAuthorization.state(
                for: await scheduler.authorizationStatus()
            )
            return
        }

        guard await isAuthorized() else {
            appliedPlan = nil
            return
        }

        let plan = NotificationPlanner.plan(
            events: events,
            selectedCalendarIDs: preferences.selectedCalendarIdentifiers,
            now: now,
            leadMinutes: preferences.notificationLeadMinutes
        )

        guard plan != appliedPlan else { return }

        appliedPlan = nil
        scheduler.removeAllPending()
        var scheduledCount = 0
        for planned in plan {
            let isScheduled = await schedule(planned)
            scheduledCount += isScheduled ? 1 : 0
        }
        if scheduledCount == plan.count {
            appliedPlan = plan
        }
        Log.notifications.debug("Scheduled \(scheduledCount) of \(plan.count) notifications")
    }

    private func isAuthorized() async -> Bool {
        let status = await scheduler.authorizationStatus()
        Log.notifications.debug("Authorization status: \(status.rawValue, privacy: .public)")
        authorizationState = NotificationAuthorization.state(for: status)

        switch authorizationState {
        case .allowed:
            return true
        case .undetermined:
            do {
                let granted = try await scheduler.requestAuthorization()
                authorizationState = granted ? .allowed : .blocked
                return granted
            } catch {
                Log.notifications.error("Authorization request failed: \(error.localizedDescription, privacy: .public)")
                authorizationState = .blocked
                return false
            }
        case .blocked:
            // macOS never re-prompts once refused, so the only way out is the
            // Notifications pane — which is what the settings panel now offers.
            Log.notifications.info("Notifications not permitted")
            return false
        }
    }

    /// A start with a meeting link is filed under the category that carries the
    /// Join button, with the link it opens.
    static func content(for planned: PlannedNotification, locale: Locale = .current) -> UNMutableNotificationContent {
        let content = UNMutableNotificationContent()
        content.title = planned.displayTitle(locale: locale)
        content.body = planned.message(locale: locale)
        content.sound = .default
        if let joinURL = planned.joinURL {
            content.categoryIdentifier = NotificationActions.joinableCategory
            content.userInfo = NotificationActions.userInfo(joinURL: joinURL)
        }
        return content
    }

    private func schedule(_ planned: PlannedNotification) async -> Bool {
        let content = Self.content(for: planned)

        let components = Calendar.current.dateComponents(
            [.year, .month, .day, .hour, .minute, .second],
            from: planned.fireDate
        )

        let request = UNNotificationRequest(
            identifier: planned.identifier,
            content: content,
            trigger: UNCalendarNotificationTrigger(dateMatching: components, repeats: false)
        )

        do {
            try await scheduler.add(request)
            return true
        } catch {
            Log.notifications.error("Scheduling failed: \(error.localizedDescription, privacy: .public)")
            return false
        }
    }
}
