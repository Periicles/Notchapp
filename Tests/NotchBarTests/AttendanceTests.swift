import EventKit
@testable import NotchBar
import XCTest

final class AttendanceTests: XCTestCase {
    private struct Guest: Attendee {
        var isCurrentUser = false
        var participantStatus: EKParticipantStatus
    }

    func test_anInvitationTheUserDeclined_isDeclined() {
        let guests = [
            Guest(participantStatus: .accepted),
            Guest(isCurrentUser: true, participantStatus: .declined),
        ]

        XCTAssertTrue(Attendance.userDeclined(guests))
    }

    func test_someoneElseDeclining_doesNotCount() {
        let guests = [
            Guest(participantStatus: .declined),
            Guest(isCurrentUser: true, participantStatus: .accepted),
        ]

        XCTAssertFalse(Attendance.userDeclined(guests))
    }

    func test_anUnansweredOrTentativeInvitation_isKept() {
        for status in [EKParticipantStatus.pending, .tentative, .unknown] {
            XCTAssertFalse(Attendance.userDeclined([Guest(isCurrentUser: true, participantStatus: status)]))
        }
    }

    func test_anEventWithoutGuests_isKept() {
        XCTAssertFalse(Attendance.userDeclined([Guest]()))
    }
}
