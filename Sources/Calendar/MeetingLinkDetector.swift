import Foundation

enum MeetingLinkDetector {
    static func detect(url: URL?, location: String?, notes: String?) -> URL? {
        if let url, isMeetingURL(url) { return url }
        if let fromLocation = firstMeetingURL(in: location) { return fromLocation }
        return firstMeetingURL(in: notes)
    }

    private static func firstMeetingURL(in text: String?) -> URL? {
        guard let text, !text.isEmpty,
              let detector = try? NSDataDetector(types: NSTextCheckingResult.CheckingType.link.rawValue) else {
            return nil
        }
        let range = NSRange(text.startIndex..., in: text)
        return detector.matches(in: text, range: range)
            .compactMap(\.url)
            .first(where: isMeetingURL)
    }

    private static let safeLinksHostSuffix = ".safelinks.protection.outlook.com"
    private static let safeLinksTargetItem = "url"

    /// Outlook rewrites the links of an invitation into Safe Links, so the
    /// wrapped address is the one to judge. The wrapper is still what gets
    /// opened: unwrapping it would skip the organisation's scan.
    private static func isMeetingURL(_ url: URL) -> Bool {
        guard url.scheme == "https", let host = url.host()?.lowercased() else { return false }
        guard host.hasSuffix(safeLinksHostSuffix) else { return isProviderURL(url, host: host) }
        guard let target = safeLinksTarget(of: url),
              target.scheme == "https",
              let targetHost = target.host()?.lowercased() else { return false }
        return isProviderURL(target, host: targetHost)
    }

    private static func safeLinksTarget(of url: URL) -> URL? {
        URLComponents(url: url, resolvingAgainstBaseURL: false)?
            .queryItems?
            .first { $0.name == safeLinksTargetItem }?
            .value
            .flatMap(URL.init(string:))
    }

    private static func isProviderURL(_ url: URL, host: String) -> Bool {
        let path = url.path
        switch host {
        case "meet.google.com", "teams.microsoft.com", "teams.live.com":
            return true
        case "meet.jit.si":
            return isRoomPath(url)
        case "facetime.apple.com":
            return path.hasPrefix("/join")
        case "app.slack.com":
            return path.hasPrefix("/huddle/")
        default:
            return isTenantProviderURL(url, host: host)
        }
    }

    /// Providers that also serve meetings from per-organisation subdomains.
    private static func isTenantProviderURL(_ url: URL, host: String) -> Bool {
        if isHost(host, within: "zoom.us") {
            return ["/j/", "/my/", "/w/"].contains { url.path.hasPrefix($0) }
        }
        if isHost(host, within: "whereby.com") {
            return isRoomPath(url)
        }
        return host.hasSuffix(".webex.com")
    }

    private static func isHost(_ host: String, within domain: String) -> Bool {
        host == domain || host.hasSuffix(".\(domain)")
    }

    /// A room address is a single path segment: the bare domain is the home
    /// page, and deeper paths are the provider's own pages.
    private static func isRoomPath(_ url: URL) -> Bool {
        url.pathComponents.count == 2
    }
}
