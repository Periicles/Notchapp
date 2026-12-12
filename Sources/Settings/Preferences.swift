@preconcurrency import EventKit
import Foundation
import SwiftUI

@MainActor
final class Preferences: ObservableObject {
    private enum Keys {
        static let selectedCalendarIdentifiers = "selectedCalendarIdentifiers"
        static let showsMenuBarCountdown = "showsMenuBarCountdown"
        static let showsCountdownToNextEvent = "showsCountdownToNextEvent"
        static let notifiesBeforeEvents = "notifiesBeforeEvents"
        static let showsRestingProgressLine = "showsRestingProgressLine"
        static let showsTodayAgenda = "showsTodayAgenda"
        static let notificationLeadMinutes = "notificationLeadMinutes"
        static let legacySingleIdentifier = "selectedCalendarIdentifier"
        static let legacySelectedCalendarIDs = "selectedCalendarIDs"
        static let legacyShowsNoMeetingState = "showsNoMeetingState"
    }

    @Published var selectedCalendarIdentifiers: Set<String> {
        didSet {
            defaults.set(Array(selectedCalendarIdentifiers).sorted(), forKey: Keys.selectedCalendarIdentifiers)
            Log.preferences.debug("Selected calendars changed (\(self.selectedCalendarIdentifiers.count))")
        }
    }

    /// On by default: at rest the notch draws nothing, so without this the app
    /// gives away no information at all until the user hovers.
    @Published var showsMenuBarCountdown: Bool {
        didSet {
            defaults.set(showsMenuBarCountdown, forKey: Keys.showsMenuBarCountdown)
            Log.preferences.debug("Menu-bar countdown \(self.showsMenuBarCountdown ? "on" : "off", privacy: .public)")
        }
    }

    /// On by default, and only read while the countdown itself is on: with
    /// nothing running, the menu bar counts down to the next event of the day.
    @Published var showsCountdownToNextEvent: Bool {
        didSet {
            defaults.set(showsCountdownToNextEvent, forKey: Keys.showsCountdownToNextEvent)
            let state = self.showsCountdownToNextEvent ? "on" : "off"
            Log.preferences.debug("Countdown to the next event \(state, privacy: .public)")
        }
    }

    /// Off by default: turning it on triggers the system notification prompt, so
    /// it has to be a deliberate choice rather than something the app assumes.
    @Published var notifiesBeforeEvents: Bool {
        didSet {
            defaults.set(notifiesBeforeEvents, forKey: Keys.notifiesBeforeEvents)
            Log.preferences.debug("Event notifications \(self.notifiesBeforeEvents ? "on" : "off", privacy: .public)")
        }
    }

    /// How long before a start or an end the notifications fire. Only the values
    /// of `NotificationPlanner.leadTimeOptions` are offered.
    @Published var notificationLeadMinutes: Int {
        didSet {
            defaults.set(notificationLeadMinutes, forKey: Keys.notificationLeadMinutes)
            Log.preferences.debug("Notification lead time \(self.notificationLeadMinutes) min")
        }
    }

    /// Off by default: it is the only thing NotchBar draws at rest, and what it
    /// costs — sliding with the desktop during an interactive Space switch — is
    /// for the user to accept, not for the app to assume.
    @Published var showsRestingProgressLine: Bool {
        didSet {
            defaults.set(showsRestingProgressLine, forKey: Keys.showsRestingProgressLine)
            let state = self.showsRestingProgressLine ? "on" : "off"
            Log.preferences.debug("Resting progress line \(state, privacy: .public)")
        }
    }

    /// Off by default: a full day of events makes the menu-bar window much
    /// taller above the settings, which not everyone wants to scroll past.
    @Published var showsTodayAgenda: Bool {
        didSet {
            defaults.set(showsTodayAgenda, forKey: Keys.showsTodayAgenda)
            Log.preferences.debug("Today's agenda \(self.showsTodayAgenda ? "on" : "off", privacy: .public)")
        }
    }

    var hasStoredSelection: Bool {
        defaults.object(forKey: Keys.selectedCalendarIdentifiers) != nil
    }

    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults

        Self.migrateIfNeeded(in: defaults)

        self.selectedCalendarIdentifiers = Set(defaults.stringArray(forKey: Keys.selectedCalendarIdentifiers) ?? [])
        self.showsMenuBarCountdown = Self.bool(in: defaults, forKey: Keys.showsMenuBarCountdown, default: true)
        self.showsCountdownToNextEvent = Self.bool(in: defaults, forKey: Keys.showsCountdownToNextEvent, default: true)
        self.notifiesBeforeEvents = Self.bool(in: defaults, forKey: Keys.notifiesBeforeEvents, default: false)
        self.notificationLeadMinutes = Self.leadMinutes(in: defaults)
        self.showsRestingProgressLine = Self.bool(in: defaults, forKey: Keys.showsRestingProgressLine, default: false)
        self.showsTodayAgenda = Self.bool(in: defaults, forKey: Keys.showsTodayAgenda, default: false)
    }

    /// `UserDefaults.bool(forKey:)` cannot distinguish "stored false" from
    /// "never set", which matters for any toggle that defaults to on.
    static func bool(in defaults: UserDefaults, forKey key: String, default defaultValue: Bool) -> Bool {
        guard let stored = defaults.object(forKey: key) as? Bool else { return defaultValue }
        return stored
    }

    /// A stored value Settings no longer offers (a hand edit, a future build
    /// that offered more) falls back to the default rather than being honoured.
    static func leadMinutes(in defaults: UserDefaults) -> Int {
        guard let stored = defaults.object(forKey: Keys.notificationLeadMinutes) as? Int,
              NotificationPlanner.leadTimeOptions.contains(stored) else {
            return NotificationPlanner.defaultLeadMinutes
        }
        return stored
    }

    func ensureDefaultSelection(using calendars: [EKCalendar], store: EKEventStore) {
        guard !hasStoredSelection else { return }

        let availableIDs = calendars.map(\.calendarIdentifier)
        let nonSubscriptionSorted = calendars
            .filter { $0.type != .subscription }
            .sorted { $0.title.localizedCaseInsensitiveCompare($1.title) == .orderedAscending }
            .map(\.calendarIdentifier)

        if let id = Self.pickDefaultIdentifier(
            available: availableIDs,
            nonSubscriptionAlphabetical: nonSubscriptionSorted,
            systemDefault: store.defaultCalendarForNewEvents?.calendarIdentifier
        ) {
            selectedCalendarIdentifiers = [id]
        }
    }

    static func pickDefaultIdentifier(
        available: [String],
        nonSubscriptionAlphabetical: [String],
        systemDefault: String?
    ) -> String? {
        if let systemDefault, available.contains(systemDefault) {
            return systemDefault
        }
        return nonSubscriptionAlphabetical.first
    }

    /// The part of the selection that can drive the panel right now. The stored
    /// selection is never pruned: a calendar also goes missing while its account
    /// resyncs, and has to be tracked again when it comes back. An empty list
    /// means the calendars are not loaded, so it rules nothing out.
    static func trackedIdentifiers(selected: Set<String>, available: [String]) -> Set<String> {
        available.isEmpty ? selected : selected.intersection(available)
    }

    static func migrateIfNeeded(in defaults: UserDefaults) {
        if defaults.object(forKey: Keys.selectedCalendarIdentifiers) == nil {
            if let single = defaults.string(forKey: Keys.legacySingleIdentifier) {
                defaults.set([single], forKey: Keys.selectedCalendarIdentifiers)
                Log.preferences.info("Migrated single calendar selection to multi-select")
            } else if let legacyArray = defaults.stringArray(forKey: Keys.legacySelectedCalendarIDs),
                      !legacyArray.isEmpty {
                defaults.set(legacyArray, forKey: Keys.selectedCalendarIdentifiers)
                Log.preferences.info("Migrated legacy multi-select selection (\(legacyArray.count) calendars)")
            }
        }
        defaults.removeObject(forKey: Keys.legacySingleIdentifier)
        defaults.removeObject(forKey: Keys.legacySelectedCalendarIDs)
        defaults.removeObject(forKey: Keys.legacyShowsNoMeetingState)
    }
}
