import Foundation

/// The Join button of a "starts in N min" notification: what is stored on the
/// notification, and what is read back when the button is pressed. Kept apart
/// from the notification centre so both halves can be tested without one.
enum NotificationActions {
    /// Only notifications whose event has a meeting link are filed under it, so
    /// the button never shows up with nothing to open.
    static let joinableCategory = "event.starting.joinable"
    static let joinAction = "join"
    static let joinURLKey = "joinURL"

    static func userInfo(joinURL: URL) -> [String: String] {
        [joinURLKey: joinURL.absoluteString]
    }

    /// The link to open for a response, or `nil` for anything but Join: a click
    /// on the notification itself only dismisses it. Only `https` comes back
    /// out, as only `https` was ever recognised as a meeting link.
    static func joinURL(actionIdentifier: String, userInfo: [AnyHashable: Any]) -> URL? {
        guard actionIdentifier == joinAction,
              let string = userInfo[joinURLKey] as? String,
              let url = URL(string: string),
              url.scheme == "https" else { return nil }
        return url
    }
}
