@testable import NotchBar
import XCTest

final class MeetingLinkDetectorTests: XCTestCase {
    func test_zoomJoinURL_inURLField() {
        let url = URL(string: "https://us02web.zoom.us/j/1234567890")!
        XCTAssertEqual(MeetingLinkDetector.detect(url: url, location: nil, notes: nil), url)
    }

    func test_googleMeet_inLocation() {
        let expected = URL(string: "https://meet.google.com/abc-defg-hij")!
        XCTAssertEqual(
            MeetingLinkDetector.detect(url: nil, location: "https://meet.google.com/abc-defg-hij", notes: nil),
            expected
        )
    }

    func test_teams_inNotes() {
        let notes = "Agenda…\nJoin: https://teams.microsoft.com/l/meetup-join/19%3ameeting_x, see you"
        XCTAssertEqual(
            MeetingLinkDetector.detect(url: nil, location: nil, notes: notes)?.host(),
            "teams.microsoft.com"
        )
    }

    func test_webexSubdomain_isDetected() {
        let url = URL(string: "https://acme.webex.com/meet/jdoe")!
        XCTAssertEqual(MeetingLinkDetector.detect(url: url, location: nil, notes: nil), url)
    }

    func test_urlFieldBeatsNotes() {
        let urlField = URL(string: "https://zoom.us/j/111")!
        let result = MeetingLinkDetector.detect(url: urlField, location: nil, notes: "https://meet.google.com/xyz-aaaa-bbb")
        XCTAssertEqual(result, urlField)
    }

    func test_nonMeetingURL_returnsNil() {
        XCTAssertNil(MeetingLinkDetector.detect(url: URL(string: "https://example.com/agenda")!, location: nil, notes: nil))
    }

    func test_plainText_returnsNil() {
        XCTAssertNil(MeetingLinkDetector.detect(url: nil, location: "Room 4B", notes: "Bring the deck"))
    }

    func test_httpScheme_returnsNil() {
        XCTAssertNil(MeetingLinkDetector.detect(url: URL(string: "http://zoom.us/j/111")!, location: nil, notes: nil))
    }

    func test_zoomWithoutJoinPath_returnsNil() {
        XCTAssertNil(MeetingLinkDetector.detect(url: URL(string: "https://zoom.us/pricing")!, location: nil, notes: nil))
    }

    // MARK: - Other providers

    private func detected(_ link: String) -> URL? {
        MeetingLinkDetector.detect(url: nil, location: nil, notes: "Join: \(link)")
    }

    func test_zoomWebinar_isDetected() {
        XCTAssertNotNil(detected("https://us02web.zoom.us/w/1234567890"))
    }

    func test_wherebyRoom_isDetected_onTheMainDomainAndSubdomains() {
        XCTAssertNotNil(detected("https://whereby.com/design-room"))
        XCTAssertNotNil(detected("https://acme.whereby.com/design-room"))
    }

    func test_jitsiRoom_isDetected() {
        XCTAssertNotNil(detected("https://meet.jit.si/DesignReview"))
    }

    func test_faceTimeLink_keepsItsFragment() {
        let link = "https://facetime.apple.com/join#v=1&p=abc&k=def"

        XCTAssertEqual(detected(link)?.absoluteString, link)
    }

    func test_slackHuddle_isDetected() {
        XCTAssertNotNil(detected("https://app.slack.com/huddle/T0123/C0456"))
    }

    func test_providerPagesThatAreNotMeetings_areIgnored() {
        for link in [
            "https://whereby.com/",
            "https://whereby.com/blog/hybrid-work",
            "https://meet.jit.si/",
            "https://facetime.apple.com/",
            "https://app.slack.com/client/T0123/C0456",
        ] {
            XCTAssertNil(detected(link), link)
        }
    }

    // MARK: - Outlook Safe Links

    private func safeLink(wrapping target: String) throws -> String {
        let encoded = try XCTUnwrap(target.addingPercentEncoding(withAllowedCharacters: .alphanumerics))
        return "https://eur01.safelinks.protection.outlook.com/?url=\(encoded)&data=05%7C02&reserved=0"
    }

    /// The wrapper is what gets opened: unwrapping it would skip the scan the
    /// organisation put in front of the link.
    func test_safeLinkAroundAMeeting_isDetected_andLeftWrapped() throws {
        let wrapped = try safeLink(wrapping: "https://teams.microsoft.com/l/meetup-join/19%3ameeting_x")

        XCTAssertEqual(detected(wrapped)?.absoluteString, wrapped)
    }

    func test_safeLinkAroundAnythingElse_isIgnored() throws {
        XCTAssertNil(detected(try safeLink(wrapping: "https://example.com/agenda")))
        XCTAssertNil(detected(try safeLink(wrapping: "http://zoom.us/j/111")))
        XCTAssertNil(detected("https://eur01.safelinks.protection.outlook.com/?data=05"))
    }
}
