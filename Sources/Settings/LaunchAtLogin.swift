import ServiceManagement

/// The part of `SMAppService` the login-item toggle uses, so it can run against
/// a fake in tests.
protocol LoginItemService {
    var status: SMAppService.Status { get }
    func register() throws
    func unregister() throws
}

extension SMAppService: LoginItemService {}

/// The "Launch at login" toggle. It always shows what the system reports rather
/// than what was clicked: flipping a stored flag back after a failure counted as
/// a new click, and two failing calls then chased each other for ever.
@MainActor
final class LaunchAtLogin: ObservableObject {
    @Published private(set) var status: SMAppService.Status

    private let service: any LoginItemService

    init(service: any LoginItemService = SMAppService.mainApp) {
        self.service = service
        self.status = service.status
    }

    /// A registration awaiting approval counts as on: it was accepted, and
    /// switching it off is how to withdraw it.
    var isEnabled: Bool {
        status == .enabled || needsApproval
    }

    var needsApproval: Bool {
        status == .requiresApproval
    }

    /// The user can change the login item in System Settings at any time.
    func refresh() {
        status = service.status
    }

    func setEnabled(_ enabled: Bool) {
        defer { refresh() }
        guard enabled != isEnabled else { return }

        do {
            if enabled {
                try service.register()
            } else {
                try service.unregister()
            }
        } catch {
            Log.preferences.error("Launch-at-login toggle failed: \(error.localizedDescription, privacy: .public)")
        }
    }
}
