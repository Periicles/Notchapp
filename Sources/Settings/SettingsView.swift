import AppKit
import EventKit
import ServiceManagement
import SwiftUI

struct SettingsView: View {
    @ObservedObject var preferences: Preferences
    @ObservedObject var calendarManager: CalendarManager
    @ObservedObject var updateChecker: UpdateChecker
    @ObservedObject var notifier: EventNotifier
    let onPreferencesChanged: () -> Void

    @StateObject private var launchAtLogin = LaunchAtLogin()

    /// Width the scroller occupies, re-read on each render so the "always show
    /// scroll bars" setting is honored without relaunching.
    private static var scrollerInset: CGFloat {
        NSScroller.scrollerWidth(for: .regular, scrollerStyle: NSScroller.preferredScrollerStyle) + 2
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("NotchBar")
                .font(.headline)

            if calendarManager.authorizationState == .denied {
                Text(
                    "Calendar access is disabled. Enable it in System Settings > Privacy & Security > Calendars.",
                    bundle: Localized.resources
                )
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            } else if calendarManager.authorizationState == .insufficient {
                Text(
                    """
                    NotchBar has write-only calendar access and cannot read your events. \
                    Switch it to Full Access in System Settings > Privacy & Security > Calendars.
                    """,
                    bundle: Localized.resources
                )
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            } else {
                Text("Tracked Calendars", bundle: Localized.resources)
                    .font(.subheadline.weight(.semibold))

                ScrollView {
                    VStack(alignment: .leading, spacing: 4) {
                        ForEach(calendarManager.availableCalendars, id: \.calendarIdentifier) { calendar in
                            calendarRow(for: calendar)
                        }
                    }
                    // Clears the scroller, which otherwise sits on top of the
                    // right-aligned checkboxes when scroll bars are always shown.
                    .padding(.trailing, Self.scrollerInset)
                }
                .frame(maxHeight: 220)
            }

            countdownRows

            settingRow("Show today's agenda", isOn: $preferences.showsTodayAgenda)

            notificationRows

            settingRow("Show a progress line under the notch", isOn: $preferences.showsRestingProgressLine)

            settingRow("Launch at login", isOn: launchAtLoginBinding)
                .onAppear {
                    launchAtLogin.refresh()
                }

            if launchAtLogin.needsApproval {
                loginApprovalNote
            }

            updateRow

            Divider()
                .padding(.top, 2)

            HStack {
                Spacer()
                Button {
                    NSApplication.shared.terminate(nil)
                } label: {
                    Text("Quit NotchBar", bundle: Localized.resources)
                }
                .buttonStyle(.plain)
                .font(.system(size: 12))
                .foregroundStyle(.secondary)
            }
        }
        .padding(14)
        .frame(width: 320)
        .onChange(of: preferences.selectedCalendarIdentifiers) { _, _ in
            onPreferencesChanged()
        }
        .onChange(of: preferences.showsMenuBarCountdown) { _, _ in
            onPreferencesChanged()
        }
        .onChange(of: preferences.showsCountdownToNextEvent) { _, _ in
            onPreferencesChanged()
        }
        .onChange(of: preferences.notifiesBeforeEvents) { _, _ in
            onPreferencesChanged()
        }
        .onChange(of: preferences.notificationLeadMinutes) { _, _ in
            onPreferencesChanged()
        }
        .onChange(of: preferences.showsRestingProgressLine) { _, _ in
            onPreferencesChanged()
        }
    }

    /// The countdown, then whether it also waits for the next event. The second
    /// row stays in place, disabled, while the countdown is off: a row that came
    /// and went resized the menu-bar window, whose corners went square meanwhile.
    @ViewBuilder
    private var countdownRows: some View {
        settingRow("Show countdown in the menu bar", isOn: $preferences.showsMenuBarCountdown)

        settingRow(
            "Also count down to the next event",
            isOn: $preferences.showsCountdownToNextEvent,
            isSubordinate: true,
            isEnabled: preferences.showsMenuBarCountdown
        )
    }

    /// The toggle, then how early, then why nothing arrives when the system
    /// refuses. How early stays in place, greyed out, while notifications are
    /// off: a row that came and went resized the menu-bar window on every
    /// toggle, and its corners went square while it did.
    @ViewBuilder
    private var notificationRows: some View {
        settingRow("Notify me before an event starts or ends", isOn: $preferences.notifiesBeforeEvents)

        leadTimeRow
            .disabled(!preferences.notifiesBeforeEvents)

        if preferences.notifiesBeforeEvents, notifier.authorizationState == .blocked {
            blockedNotificationsNote
        }
    }

    private var leadTimeRow: some View {
        let labelStyle: HierarchicalShapeStyle = preferences.notifiesBeforeEvents ? .secondary : .tertiary

        return HStack(spacing: 8) {
            Text("How long before", bundle: Localized.resources)
                .foregroundStyle(labelStyle)
                .frame(maxWidth: .infinity, alignment: .leading)

            Picker("", selection: $preferences.notificationLeadMinutes) {
                ForEach(NotificationPlanner.leadTimeOptions, id: \.self) { minutes in
                    Text("\(minutes) min", bundle: Localized.resources)
                        .tag(minutes)
                }
            }
            .pickerStyle(.menu)
            .labelsHidden()
            .fixedSize()
        }
    }

    /// macOS only ever asks once. After a refusal the toggle above promises
    /// something that never happens unless the user is told where to undo it.
    private var blockedNotificationsNote: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("Notifications are blocked for NotchBar in System Settings.", bundle: Localized.resources)
                .font(.footnote)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            Button {
                NSWorkspace.shared.open(NotificationAuthorization.systemSettingsURL)
            } label: {
                Text("Open System Settings", bundle: Localized.resources)
            }
        }
    }

    private var launchAtLoginBinding: Binding<Bool> {
        Binding(get: { launchAtLogin.isEnabled }, set: { launchAtLogin.setEnabled($0) })
    }

    private var loginApprovalNote: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("Allow NotchBar under Login Items to launch it at login.", bundle: Localized.resources)
                .font(.footnote)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            Button {
                SMAppService.openSystemSettingsLoginItems()
            } label: {
                Text("Open System Settings", bundle: Localized.resources)
            }
        }
    }

    /// How far a row that only matters while the one above is on sits in.
    private static let subordinateIndent: CGFloat = 12

    /// One settings line: label flush left, control flush right. A plain
    /// `Toggle` sizes itself to its label, so rows with different label lengths
    /// end up with their switches at different x positions. A subordinate row
    /// is indented and greyed; a disabled one is greyed further.
    private func settingRow(
        _ title: LocalizedStringKey,
        isOn: Binding<Bool>,
        isSubordinate: Bool = false,
        isEnabled: Bool = true
    ) -> some View {
        HStack(spacing: 8) {
            Text(title, bundle: Localized.resources)
                .foregroundStyle(Self.labelStyle(isSubordinate: isSubordinate, isEnabled: isEnabled))
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.leading, isSubordinate ? Self.subordinateIndent : 0)

            Toggle("", isOn: isOn)
                .toggleStyle(.switch)
                .labelsHidden()
        }
        .disabled(!isEnabled)
    }

    private static func labelStyle(isSubordinate: Bool, isEnabled: Bool) -> HierarchicalShapeStyle {
        guard isEnabled else { return .tertiary }
        return isSubordinate ? .secondary : .primary
    }

    /// The status goes under the button rather than beside it: side by side,
    /// the French label and a long version string cannot share 292pt.
    private var updateRow: some View {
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

    private func calendarRow(for calendar: EKCalendar) -> some View {
        let isSelected = preferences.selectedCalendarIdentifiers.contains(calendar.calendarIdentifier)
        let dotColor = Color(nsColor: NSColor(cgColor: calendar.cgColor) ?? .controlAccentColor)

        return Button {
            preferences.selectedCalendarIdentifiers.formSymmetricDifference([calendar.calendarIdentifier])
        } label: {
            HStack(spacing: 8) {
                Circle()
                    .fill(dotColor)
                    .frame(width: 8, height: 8)

                Text(calendar.title)
                    .font(.system(size: 12))
                    .foregroundStyle(.primary)

                Spacer(minLength: 8)

                Image(systemName: isSelected ? "checkmark.square.fill" : "square")
                    .foregroundStyle(isSelected ? Color.accentColor : Color.secondary)
                    .font(.system(size: 14))
            }
            .contentShape(Rectangle())
            .padding(.vertical, 2)
        }
        .buttonStyle(.plain)
    }
}
