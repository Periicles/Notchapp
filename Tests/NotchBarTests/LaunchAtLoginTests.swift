@testable import NotchBar
import ServiceManagement
import XCTest

@MainActor
final class LaunchAtLoginTests: XCTestCase {
    func test_enabling_registersOnce() {
        let service = FakeLoginItemService(status: .notRegistered, statusAfterRegister: .enabled)
        let loginItem = LaunchAtLogin(service: service)

        loginItem.setEnabled(true)

        XCTAssertTrue(loginItem.isEnabled)
        XCTAssertEqual(service.registrations, 1)
        XCTAssertEqual(service.unregistrations, 0)
    }

    func test_aFailedRegistration_leavesTheToggleOff_withoutUnregistering() {
        let service = FakeLoginItemService(status: .notRegistered, fails: true)
        let loginItem = LaunchAtLogin(service: service)

        loginItem.setEnabled(true)

        XCTAssertFalse(loginItem.isEnabled)
        XCTAssertEqual(service.registrations, 1)
        XCTAssertEqual(service.unregistrations, 0)
    }

    func test_aFailedUnregistration_leavesTheToggleOn_withoutRegistering() {
        let service = FakeLoginItemService(status: .enabled, fails: true)
        let loginItem = LaunchAtLogin(service: service)

        loginItem.setEnabled(false)

        XCTAssertTrue(loginItem.isEnabled)
        XCTAssertEqual(service.registrations, 0)
        XCTAssertEqual(service.unregistrations, 1)
    }

    func test_aRegistrationAwaitingApproval_staysOn_andSaysSo() {
        let service = FakeLoginItemService(status: .notRegistered, statusAfterRegister: .requiresApproval)
        let loginItem = LaunchAtLogin(service: service)

        loginItem.setEnabled(true)

        XCTAssertTrue(loginItem.isEnabled)
        XCTAssertTrue(loginItem.needsApproval)
    }

    func test_refresh_picksUpAChangeMadeInSystemSettings() {
        let service = FakeLoginItemService(status: .enabled)
        let loginItem = LaunchAtLogin(service: service)

        service.status = .notRegistered
        loginItem.refresh()

        XCTAssertFalse(loginItem.isEnabled)
    }
}

private final class FakeLoginItemService: LoginItemService {
    var status: SMAppService.Status
    private(set) var registrations = 0
    private(set) var unregistrations = 0
    private let statusAfterRegister: SMAppService.Status
    private let fails: Bool

    init(
        status: SMAppService.Status,
        statusAfterRegister: SMAppService.Status = .enabled,
        fails: Bool = false
    ) {
        self.status = status
        self.statusAfterRegister = statusAfterRegister
        self.fails = fails
    }

    func register() throws {
        registrations += 1
        if fails { throw Refused() }
        status = statusAfterRegister
    }

    func unregister() throws {
        unregistrations += 1
        if fails { throw Refused() }
        status = .notRegistered
    }

    private struct Refused: Error {}
}
