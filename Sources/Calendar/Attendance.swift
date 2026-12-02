import EventKit

/// The part of `EKParticipant` read here. EventKit offers no way to build one,
/// so tests stand in their own.
protocol Attendee {
    var isCurrentUser: Bool { get }
    var participantStatus: EKParticipantStatus { get }
}

extension EKParticipant: Attendee {}

enum Attendance {
    /// Only an explicit "no" counts: an unanswered or tentative invitation is
    /// still a meeting the user may walk into.
    static func userDeclined(_ attendees: [some Attendee]) -> Bool {
        attendees.contains { $0.isCurrentUser && $0.participantStatus == .declined }
    }
}
