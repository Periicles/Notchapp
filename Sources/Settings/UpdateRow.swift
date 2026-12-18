import AppKit
import SwiftUI

/// The update check of the settings window: the button, and what it found.
struct UpdateRow: View {
    @ObservedObject var updateChecker: UpdateChecker

    /// The status goes under the button rather than beside it: side by side,
    /// the French label and a long version string cannot share 292pt.
    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Button {
                Task { await updateChecker.check() }
            } label: {
                Text("Check for Updates", bundle: Localized.resources)
            }
            .disabled(!updateChecker.canCheck)

            updateStatus
                .font(.footnote)
                .foregroundStyle(.secondary)
        }
    }

    @ViewBuilder
    private var updateStatus: some View {
        switch updateChecker.state {
        case .idle:
            EmptyView()
        case .checking:
            ProgressView()
                .controlSize(.mini)
        case .upToDate:
            Text("Up to date", bundle: Localized.resources)
        case .failed:
            Text("Couldn't check", bundle: Localized.resources)
        case let .available(version, releasePage):
            Button {
                NSWorkspace.shared.open(releasePage)
            } label: {
                Text("Version \(version.description) available", bundle: Localized.resources)
                    .underline()
            }
            .buttonStyle(.plain)
            .foregroundStyle(Color.accentColor)
        }
    }
}
