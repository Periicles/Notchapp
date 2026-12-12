@testable import NotchBar
import UserNotifications
import XCTest

@MainActor
final class EventNotifierIntegrationTests: XCTestCase {
    private let now = Date(timeIntervalSinceReferenceDate: 800_000_000)

    private func upcomingEvent() -> CalendarEvent {
        Fixtures.event(title: "Standup", start: 3600, duration: 1800, relativeTo: now)
    }

    func test_sync_doesNothing_whenNotRunningInAnAppBundle() async {
        let scheduler = FakeScheduler()
        let notifier = EventNotifier(scheduler: scheduler, isAvailable: false)

        await notifier.sync(events: [upcomingEvent()], preferences: Fixtures.preferences(notifies: true), now: now)

        XCTAssertEqual(scheduler.removalCount, 0)
        XCTAssertTrue(scheduler.addedRequests.isEmpty)
    }

    func test_sync_clearsPendingAndReportsState_whenNotificationsAreOff() async {
        let scheduler = FakeScheduler(status: .denied)
        let notifier = EventNotifier(scheduler: scheduler, isAvailable: true)

        await notifier.sync(events: [upcomingEvent()], preferences: Fixtures.preferences(notifies: false), now: now)

        XCTAssertEqual(scheduler.removalCount, 1)
        XCTAssertTrue(scheduler.addedRequests.isEmpty)
        XCTAssertEqual(notifier.authorizationState, .blocked)
    }

    func test_sync_schedulesOneNotificationPerBoundary_whenAuthorized() async {
        let scheduler = FakeScheduler(status: .authorized)
        let notifier = EventNotifier(scheduler: scheduler, isAvailable: true)

        await notifier.sync(events: [upcomingEvent()], preferences: Fixtures.preferences(notifies: true), now: now)

        XCTAssertEqual(scheduler.addedRequests.count, 2)
        XCTAssertEqual(scheduler.addedRequests.first?.content.title, "Standup")
        XCTAssertEqual(notifier.authorizationState, .allowed)
    }

    func test_sync_replacesThePendingSet_ratherThanDiffingIt() async {
        let scheduler = FakeScheduler(status: .authorized)
        let notifier = EventNotifier(scheduler: scheduler, isAvailable: true)
        let preferences = Fixtures.preferences(notifies: true)

        await notifier.sync(events: [upcomingEvent()], preferences: preferences, now: now)
        await notifier.sync(events: [], preferences: preferences, now: now)

        XCTAssertEqual(scheduler.removalCount, 2)
    }

    func test_sync_leavesThePendingSetAlone_whenThePlanIsUnchanged() async {
        let scheduler = FakeScheduler(status: .authorized)
        let notifier = EventNotifier(scheduler: scheduler, isAvailable: true)
        let preferences = Fixtures.preferences(notifies: true)
        let events = [upcomingEvent()]

        await notifier.sync(events: events, preferences: preferences, now: now)
        await notifier.sync(events: events, preferences: preferences, now: now.addingTimeInterval(30))

        XCTAssertEqual(scheduler.removalCount, 1)
        XCTAssertEqual(scheduler.addedRequests.count, 2)
    }

    func test_sync_retries_afterASchedulingFailure() async {
        let scheduler = FakeScheduler(status: .authorized, addFails: true)
        let notifier = EventNotifier(scheduler: scheduler, isAvailable: true)
        let preferences = Fixtures.preferences(notifies: true)
        let events = [upcomingEvent()]

        await notifier.sync(events: events, preferences: preferences, now: now)
        scheduler.stopFailingAdds()
        await notifier.sync(events: events, preferences: preferences, now: now)

        XCTAssertEqual(scheduler.pendingRequests.count, 2)
    }

    func test_sync_reschedules_afterNotificationsWereBlocked() async {
        let scheduler = FakeScheduler(status: .authorized)
        let notifier = EventNotifier(scheduler: scheduler, isAvailable: true)
        let preferences = Fixtures.preferences(notifies: true)
        let events = [upcomingEvent()]

        await notifier.sync(events: events, preferences: preferences, now: now)
        scheduler.setStatus(.denied)
        await notifier.sync(events: events, preferences: preferences, now: now)
        scheduler.setStatus(.authorized)
        await notifier.sync(events: events, preferences: preferences, now: now)

        XCTAssertEqual(scheduler.removalCount, 2)
    }

    func test_turningNotificationsOff_duringASync_leavesNothingPending() async {
        let scheduler = FakeScheduler(status: .authorized)
        let notifier = EventNotifier(scheduler: scheduler, isAvailable: true)
        let preferences = Fixtures.preferences(notifies: true)
        let events = [upcomingEvent()]
        let referenceDate = now

        scheduler.holdNextAdd()
        let enabled = Task { await notifier.sync(events: events, preferences: preferences, now: referenceDate) }
        while !scheduler.isHoldingAnAdd { await Task.yield() }

        preferences.notifiesBeforeEvents = false
        let disabled = Task { await notifier.sync(events: events, preferences: preferences, now: referenceDate) }
        for _ in 0..<20 { await Task.yield() }
        scheduler.releaseHeldAdd()
        await enabled.value
        await disabled.value

        XCTAssertTrue(scheduler.pendingRequests.isEmpty)
    }

    func test_sync_asksOnce_whenAuthorizationIsUndetermined() async {
        let scheduler = FakeScheduler(status: .notDetermined, grantsRequest: true)
        let notifier = EventNotifier(scheduler: scheduler, isAvailable: true)

        await notifier.sync(events: [upcomingEvent()], preferences: Fixtures.preferences(notifies: true), now: now)

        XCTAssertEqual(scheduler.authorizationRequestCount, 1)
        XCTAssertEqual(notifier.authorizationState, .allowed)
        XCTAssertEqual(scheduler.addedRequests.count, 2)
    }

    func test_sync_schedulesNothing_whenThePromptIsRefused() async {
        let scheduler = FakeScheduler(status: .notDetermined, grantsRequest: false)
        let notifier = EventNotifier(scheduler: scheduler, isAvailable: true)

        await notifier.sync(events: [upcomingEvent()], preferences: Fixtures.preferences(notifies: true), now: now)

        XCTAssertEqual(notifier.authorizationState, .blocked)
        XCTAssertTrue(scheduler.addedRequests.isEmpty)
    }

    func test_sync_treatsAFailedPromptAsBlocked() async {
        let scheduler = FakeScheduler(status: .notDetermined, requestFails: true)
        let notifier = EventNotifier(scheduler: scheduler, isAvailable: true)

        await notifier.sync(events: [upcomingEvent()], preferences: Fixtures.preferences(notifies: true), now: now)

        XCTAssertEqual(notifier.authorizationState, .blocked)
        XCTAssertTrue(scheduler.addedRequests.isEmpty)
    }

    func test_sync_neverReprompts_afterARefusal() async {
        let scheduler = FakeScheduler(status: .denied)
        let notifier = EventNotifier(scheduler: scheduler, isAvailable: true)

        await notifier.sync(events: [upcomingEvent()], preferences: Fixtures.preferences(notifies: true), now: now)

        XCTAssertEqual(scheduler.authorizationRequestCount, 0)
        XCTAssertEqual(scheduler.removalCount, 0)
    }

    func test_sync_survivesASchedulingFailure() async {
        let scheduler = FakeScheduler(status: .authorized, addFails: true)
        let notifier = EventNotifier(scheduler: scheduler, isAvailable: true)

        await notifier.sync(events: [upcomingEvent()], preferences: Fixtures.preferences(notifies: true), now: now)

        XCTAssertTrue(scheduler.addedRequests.isEmpty)
        XCTAssertEqual(notifier.authorizationState, .allowed)
    }

    func test_sync_ignoresEventsOfUntrackedCalendars() async {
        let scheduler = FakeScheduler(status: .authorized)
        let notifier = EventNotifier(scheduler: scheduler, isAvailable: true)
        let other = Fixtures.event(start: 3600, duration: 1800, calendarID: "other", relativeTo: now)

        await notifier.sync(events: [other], preferences: Fixtures.preferences(notifies: true), now: now)

        XCTAssertTrue(scheduler.addedRequests.isEmpty)
    }

    func test_sync_givesAJoinButton_toTheStartOfAnEventWithAMeetingLink() async throws {
        let scheduler = FakeScheduler(status: .authorized)
        let notifier = EventNotifier(scheduler: scheduler, isAvailable: true)
        let link = try XCTUnwrap(URL(string: "https://meet.google.com/abc-defg-hij"))
        let event = Fixtures.event(title: "Standup", start: 3600, duration: 1800, joinURL: link, relativeTo: now)

        await notifier.sync(events: [event], preferences: Fixtures.preferences(notifies: true), now: now)

        let requests = scheduler.addedRequests
        XCTAssertEqual(requests.count, 2)
        XCTAssertEqual(requests[0].content.categoryIdentifier, NotificationActions.joinableCategory)
        XCTAssertEqual(
            NotificationActions.joinURL(
                actionIdentifier: NotificationActions.joinAction,
                userInfo: requests[0].content.userInfo
            ),
            link
        )
        XCTAssertEqual(requests[1].content.categoryIdentifier, "", "the end of an event has nothing to join")
    }

    func test_sync_givesNoJoinButton_withoutAMeetingLink() async {
        let scheduler = FakeScheduler(status: .authorized)
        let notifier = EventNotifier(scheduler: scheduler, isAvailable: true)

        await notifier.sync(events: [upcomingEvent()], preferences: Fixtures.preferences(notifies: true), now: now)

        XCTAssertTrue(scheduler.addedRequests.allSatisfy { $0.content.categoryIdentifier.isEmpty })
    }

    func test_sync_usesTheChosenLeadTime() async {
        let scheduler = FakeScheduler(status: .authorized)
        let notifier = EventNotifier(scheduler: scheduler, isAvailable: true)
        let preferences = Fixtures.preferences(notifies: true)
        preferences.notificationLeadMinutes = 10
        let expected = Calendar.current.dateComponents(
            [.year, .month, .day, .hour, .minute, .second],
            from: now.addingTimeInterval(3600 - 600)
        )

        await notifier.sync(events: [upcomingEvent()], preferences: preferences, now: now)

        let start = scheduler.addedRequests.first
        let fire = (start?.trigger as? UNCalendarNotificationTrigger)?.dateComponents
        XCTAssertEqual(fire?.day, expected.day)
        XCTAssertEqual(fire?.hour, expected.hour)
        XCTAssertEqual(fire?.minute, expected.minute)
        XCTAssertEqual(
            start?.content.body,
            Localized.string("Starts in \(10) min"),
            "the message has to name the same delay"
        )
    }
}
