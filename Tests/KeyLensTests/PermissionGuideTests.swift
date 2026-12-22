import AppKit
import XCTest
@testable import KeyLensCore

@MainActor
final class PermissionGuideTests: XCTestCase {
    func testGrantObservedBeforeGuidePoll() {
        let (defaults, suite) = makeIsolatedDefaults()
        defer { defaults.removePersistentDomain(forName: suite) }
        let permission = StaticInputMonitoringPermission(status: .unknown)
        let monitor = NoopKeyboardMonitor()
        let model = AppModel(defaults: defaults, permission: permission, keyboardMonitor: monitor,
                             rawHIDTransport: MockRawHIDTransport(), fadeScheduler: ManualFadeScheduler(),
                             karabinerFileURL: nil, cornixReportCounter: MockCornixKeyboardReportCounter())
        model.start()
        defer { model.stop() }
        let controls = GuideControls(model: model) {}
        controls.perform(.primary)
        XCTAssertEqual(permission.requestCount, 1)
        XCTAssertFalse(monitor.isRunning)
        let before = monitor.startCount
        permission.status = .granted
        model.refreshPermissions()
        model.checkGuidePermission()
        XCTAssertEqual(monitor.startCount, before + 1)
        let event = KeyboardHIDEvent(device: HIDDeviceInfo(vendorID: 1, productID: 2,
            productName: "Test", transport: "USB"), usagePage: 7, usage: 4, value: 1, isDown: true)
        monitor.onEvent?(event)
        XCTAssertTrue(model.hasReceivedKeyboardInput)
        XCTAssertTrue(model.isOverlayShown)
        XCTAssertEqual(model.keyPresentation(for: "a")?.isPressed, true)
        permission.status = .denied
        model.refreshPermissions()
        monitor.onEvent?(event)
        XCTAssertFalse(monitor.isRunning)
        XCTAssertFalse(model.isPermissionGranted)
        XCTAssertFalse(model.hasReceivedKeyboardInput)
        XCTAssertFalse(model.isOverlayShown)
    }

    func testGuideTransitionsAndKeyboard() throws {
        let (defaults, suite) = makeIsolatedDefaults()
        defer { defaults.removePersistentDomain(forName: suite) }
        let permission = StaticInputMonitoringPermission(status: .unknown)
        let monitor = NoopKeyboardMonitor()
        let model = AppModel(defaults: defaults, permission: permission, keyboardMonitor: monitor,
                             rawHIDTransport: MockRawHIDTransport(), fadeScheduler: ManualFadeScheduler(),
                             karabinerFileURL: nil, cornixReportCounter: MockCornixKeyboardReportCounter())
        model.start()
        defer { model.stop() }
        XCTAssertEqual(model.inputMonitoringStatus, .unknown)
        permission.status = .denied
        model.checkGuidePermission()
        XCTAssertEqual(model.inputMonitoringStatus, .denied)
        XCTAssertEqual(monitor.startCount, 0)

        var closed = 0
        let controls = GuideControls(model: model) { closed += 1 }
        let panel = PermissionPanel.make(controls: controls)
        defer { panel.close() }
        XCTAssertTrue(panel.canBecomeKey)
        XCTAssertFalse(panel.styleMask.contains(.titled))
        XCTAssertNil(panel.toolbar)
        XCTAssertTrue(panel.isMovableByWindowBackground)
        XCTAssertFalse(panel.isOpaque)
        XCTAssertEqual(panel.contentView?.subviews.first?.frame.size, PermissionGuideView.size)
        func press(_ code: UInt16, _ flags: NSEvent.ModifierFlags = []) throws -> Bool {
            let event = try XCTUnwrap(NSEvent.keyEvent(with: .keyDown, location: .zero,
                modifierFlags: flags, timestamp: 0, windowNumber: 0, context: nil,
                characters: "", charactersIgnoringModifiers: "", isARepeat: false, keyCode: code))
            return controls.handle(event)
        }
        XCTAssertFalse(try press(48, .command))
        XCTAssertTrue(try press(48, .shift))
        XCTAssertEqual(controls.focus, .close)
        XCTAssertTrue(try press(123))
        XCTAssertEqual(controls.focus, .alternative)
        var revealed = false
        controls.revealApp = { revealed = true }
        XCTAssertTrue(try press(49))
        XCTAssertTrue(revealed)
        controls.openSettings = { false }
        controls.perform(.primary)
        XCTAssertTrue(controls.feedback.contains("プライバシー"))
        XCTAssertEqual(permission.requestCount, 0)
        XCTAssertFalse(model.isPermissionGranted)
        XCTAssertTrue(try press(126))
        XCTAssertEqual(controls.focus, .refresh)
        XCTAssertTrue(try press(36))
        XCTAssertFalse(controls.feedback.isEmpty)
        permission.status = .granted
        model.checkGuidePermission()
        model.checkGuidePermission()
        XCTAssertFalse(model.shouldShowPermissionGuideOnLaunch)
        XCTAssertTrue(model.isPermissionGranted)
        XCTAssertEqual(monitor.startCount, 1)
        XCTAssertTrue(try press(48))
        XCTAssertEqual(controls.focus, .close)
        XCTAssertTrue(try press(124))
        XCTAssertEqual(controls.focus, .primary)
        XCTAssertTrue(try press(36))
        XCTAssertEqual(closed, 1)
        XCTAssertTrue(try press(53))
        XCTAssertEqual(closed, 2)
        permission.status = .denied
        model.checkGuidePermission()
        XCTAssertFalse(model.isPermissionGranted)
        XCTAssertEqual(monitor.startCount, 1)
    }
}
