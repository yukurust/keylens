import ServiceManagement
import XCTest
@testable import KeyLensCore

@MainActor
final class LoginItemTests: XCTestCase {
    private final class Service: LoginItemService {
        var status: SMAppService.Status = .notRegistered
        var registrationResult: SMAppService.Status = .enabled
        var shouldFail = false
        var requests: [Bool] = []

        func register() throws {
            requests.append(true)
            if shouldFail { throw CocoaError(.fileWriteNoPermission) }
            status = registrationResult
        }

        func unregister() throws {
            requests.append(false)
            if shouldFail { throw CocoaError(.fileWriteNoPermission) }
            status = .notRegistered
        }
    }

    func testReadsWithoutWritingAndOnlyChangesOncePerTransition() {
        let service = Service()
        let item = LoginItem(service: service)
        XCTAssertEqual(item.status, .notRegistered)
        item.refresh()
        XCTAssertTrue(service.requests.isEmpty)
        item.setEnabled(true)
        item.setEnabled(true)
        XCTAssertEqual(item.status, .enabled)
        item.setEnabled(false)
        item.setEnabled(false)
        XCTAssertEqual(item.status, .notRegistered)
        XCTAssertEqual(service.requests, [true, false])
        XCTAssertNil(item.guidance)
    }

    func testExistingAndExternalRegistrationsArePreserved() {
        let service = Service()
        service.status = .enabled
        let item = LoginItem(service: service)
        XCTAssertEqual(item.status, .enabled)
        service.status = .notRegistered
        item.refresh()
        XCTAssertEqual(item.status, .notRegistered)
        service.status = .enabled
        item.setEnabled(true)
        XCTAssertTrue(service.requests.isEmpty)
        XCTAssertEqual(item.status, .enabled)
    }

    func testApprovalDoesNotRegisterAgain() {
        let service = Service()
        service.registrationResult = .requiresApproval
        let item = LoginItem(service: service)
        item.setEnabled(true)
        XCTAssertEqual(item.status, .requiresApproval)
        XCTAssertFalse(item.canToggle)
        XCTAssertNotNil(item.guidance)
        item.setEnabled(true)
        service.status = .enabled
        item.refresh()
        XCTAssertTrue(item.canToggle)
        XCTAssertNil(item.guidance)
        XCTAssertEqual(service.requests, [true])
    }

    func testMissingServiceRequiresExplicitAttemptAndReportsFailure() {
        let service = Service()
        service.status = .notFound
        let item = LoginItem(service: service)
        item.refresh()
        XCTAssertTrue(service.requests.isEmpty)
        XCTAssertTrue(item.canToggle)
        XCTAssertNotNil(item.guidance)
        service.shouldFail = true
        item.setEnabled(true)
        XCTAssertTrue(item.failed)
        XCTAssertEqual(item.status, .notFound)
        service.shouldFail = false
        item.setEnabled(true)
        XCTAssertEqual(item.status, .enabled)
        XCTAssertNil(item.guidance)
    }

    func testFailuresKeepActualStatusAndOfferRecovery() {
        let service = Service()
        service.shouldFail = true
        let item = LoginItem(service: service)
        item.setEnabled(true)
        XCTAssertEqual(item.status, .notRegistered)
        XCTAssertNotNil(item.guidance)
        service.status = .enabled
        item.setEnabled(false)
        XCTAssertEqual(item.status, .enabled)
        XCTAssertNotNil(item.guidance)
        service.shouldFail = false
        item.setEnabled(false)
        XCTAssertNil(item.guidance)
        service.registrationResult = .notRegistered
        item.setEnabled(true)
        XCTAssertNotNil(item.guidance)
    }

    func testPreviewTogglesInMemory() {
        let item = LoginItem(service: nil)
        item.setEnabled(true)
        item.refresh()
        XCTAssertEqual(item.status, .enabled)
        item.setEnabled(false)
        XCTAssertEqual(item.status, .notRegistered)
    }
}
