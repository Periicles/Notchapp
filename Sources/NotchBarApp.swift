import AppKit
import Combine
import SwiftUI
@preconcurrency import UserNotifications

@main
struct NotchBarApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate

    var body: some Scene {
        MenuBarExtra {
            AgendaView(
                calendarManager: appDelegate.calendarManager,
                preferences: appDelegate.preferences
            )
            SettingsView(
                preferences: appDelegate.preferences,
                calendarManager: appDelegate.calendarManager,
                updateChecker: appDelegate.updateChecker,
                notifier: appDelegate.notifier,
                onPreferencesChanged: {
                    appDelegate.handlePreferencesChanged()
                }
            )
            Divider()
            Button {
                Task {
                    await appDelegate.calendarManager.refreshEvents(using: appDelegate.preferences)
                    appDelegate.progressModel.refreshSnapshot()
                }
            } label: {
                Text("Refresh Events", bundle: Localized.resources)
            }
            Button {
                NSApp.terminate(nil)
            } label: {
                Text("Quit", bundle: Localized.resources)
            }
        } label: {
            MenuBarStatusLabel(
                progressModel: appDelegate.progressModel,
                preferences: appDelegate.preferences
            )
        }
        .menuBarExtraStyle(.window)
    }
}

/// The status item itself: icon alone, plus the remaining time of the running
/// event — or the wait for the next one — when the countdown preference is on.
/// This is the only place NotchBar shows anything without being hovered.
struct MenuBarStatusLabel: View {
    @ObservedObject var progressModel: EventProgressModel
    @ObservedObject var preferences: Preferences

    var body: some View {
        if let countdown = progressModel.menuBarText {
            // Nothing left to count down means the countdown is a wait.
            let label: LocalizedStringKey = progressModel.snapshot.remainingSeconds == nil
                ? "Next event"
                : "Remaining"
            HStack(spacing: 4) {
                Image(systemName: "capsule.tophalf.filled")
                Text(countdown)
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text(label, bundle: Localized.resources))
            .accessibilityValue(Text(countdown))
        } else {
            Image(systemName: "capsule.tophalf.filled")
                .accessibilityLabel(Text(verbatim: "NotchBar"))
        }
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    let preferences = Preferences()
    let calendarManager = CalendarManager()
    let progressModel = EventProgressModel()
    let updateChecker = UpdateChecker()

    let notifier = EventNotifier()
    private var panelController: NotchPanelController?
    private var cancellables = Set<AnyCancellable>()

    func applicationWillFinishLaunching(_ notification: Notification) {
        installNotificationResponder()
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)
        panelController = NotchPanelController(
            calendarManager: calendarManager,
            progressModel: progressModel,
            preferences: preferences,
            updateChecker: updateChecker,
            notifier: notifier,
            onPreferencesChanged: { [weak self] in
                self?.handlePreferencesChanged()
            }
        )
        progressModel.bind(to: calendarManager, preferences: preferences)
        observeEventsForNotifications()

        Task {
            await calendarManager.bootstrap(using: preferences)
            progressModel.refreshSnapshot()
        }
    }

    func handlePreferencesChanged() {
        Task { @MainActor in
            await calendarManager.refreshEvents(using: preferences)
            progressModel.refreshSnapshot()
            progressModel.syncIdleRefresh()
            // Without calendar access the refresh publishes nothing, and a toggle
            // change still has to reach the notifier.
            await notifier.sync(events: calendarManager.events, preferences: preferences)
        }
    }

    /// Every refreshed window is republished, so notifications follow the
    /// calendar without the manager knowing anything about them.
    private func observeEventsForNotifications() {
        calendarManager.$events
            .sink { [weak self] events in
                Task { @MainActor in
                    guard let self else { return }
                    await self.notifier.sync(events: events, preferences: self.preferences)
                }
            }
            .store(in: &cancellables)
    }
}

// MARK: - Notification responses

extension AppDelegate: UNUserNotificationCenterDelegate {
    /// Registers the Join button and listens for it. Done before launch
    /// completes, so a Join pressed while NotchBar was not running still
    /// arrives when the press relaunches it. Without an application bundle
    /// (`swift run`) the notification centre cannot be reached at all.
    private func installNotificationResponder() {
        guard Bundle.main.bundleIdentifier != nil else { return }

        let center = UNUserNotificationCenter.current()
        let join = UNNotificationAction(
            identifier: NotificationActions.joinAction,
            title: Localized.string("Join"),
            options: []
        )
        center.setNotificationCategories([
            UNNotificationCategory(
                identifier: NotificationActions.joinableCategory,
                actions: [join],
                intentIdentifiers: [],
                options: []
            ),
        ])
        center.delegate = self
    }

    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse,
        withCompletionHandler completionHandler: @escaping () -> Void
    ) {
        let joinURL = NotificationActions.joinURL(
            actionIdentifier: response.actionIdentifier,
            userInfo: response.notification.request.content.userInfo
        )
        if let joinURL {
            Task { @MainActor in
                NSWorkspace.shared.open(joinURL)
            }
        }
        completionHandler()
    }

    /// NotchBar counts as frontmost while its settings are open, and macOS then
    /// holds its notifications back unless told otherwise. A meeting about to
    /// start is worth a banner whatever has focus.
    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification,
        withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void
    ) {
        completionHandler([.banner, .sound])
    }
}
