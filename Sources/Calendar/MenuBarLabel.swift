import Foundation

/// Compact countdown rendered next to the menu-bar icon. It answers "how long
/// until this is over?" while an event or a break runs and, when asked to,
/// "how long until the next one?" before an event later today — a few glyphs
/// either way, so it never competes with the notch panel for detail.
enum MenuBarLabel {
    static func text(
        for snapshot: EventProgressSnapshot,
        enabled: Bool,
        includesNextEvent: Bool = false,
        locale: Locale = .current
    ) -> String? {
        guard enabled else { return nil }
        if let remaining = text(remainingSeconds: snapshot.remainingSeconds, locale: locale) {
            return remaining
        }
        guard includesNextEvent else { return nil }
        return text(secondsUntilStart: snapshot.secondsUntilStart, locale: locale)
    }

    static func text(remainingSeconds: Int?, locale: Locale = .current) -> String? {
        guard let remainingSeconds, remainingSeconds > 0 else { return nil }

        // Round up: a countdown that reads "0 min" while the event is still
        // running is wrong, and the last minute should tick away as "1 min".
        return duration(minutes: (remainingSeconds + 59) / 60, locale: locale)
    }

    /// The wait before the next event. Worded apart from the remaining time,
    /// which it would otherwise read exactly like: `in 12 min` is a wait,
    /// `12 min` is what is left.
    static func text(secondsUntilStart: Int?, locale: Locale = .current) -> String? {
        guard let secondsUntilStart, secondsUntilStart >= 0 else { return nil }

        // Round down, as the panel's "Starts in" and "Next: … in" do, so that
        // the two never read a minute apart; under a minute both say "now".
        let totalMinutes = secondsUntilStart / 60
        guard totalMinutes > 0 else { return Localized.string("now", locale: locale) }
        return Localized.string("in \(duration(minutes: totalMinutes, locale: locale))", locale: locale)
    }

    private static func duration(minutes totalMinutes: Int, locale: Locale) -> String {
        let hours = totalMinutes / 60
        let minutes = totalMinutes % 60

        guard hours > 0 else {
            return Localized.string("\(minutes) min", locale: locale)
        }

        let paddedMinutes = String(format: "%02d", minutes)
        return Localized.string("\(hours)h\(paddedMinutes)", locale: locale)
    }
}
