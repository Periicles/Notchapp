import SwiftUI

/// The colour of a running event as its end closes in: orange for the last five
/// minutes, red for the last one.
enum EndingWarning {
    static let warningThreshold: TimeInterval = 5 * 60
    static let alertThreshold: TimeInterval = 60

    /// An event no longer than the warning keeps its own colour: a warning that
    /// lasts from the first second to the last says nothing.
    static func tint(base: Color, remaining: TimeInterval, duration: TimeInterval) -> Color {
        guard duration > warningThreshold, remaining <= warningThreshold else { return base }
        return remaining <= alertThreshold ? .red : .orange
    }
}
