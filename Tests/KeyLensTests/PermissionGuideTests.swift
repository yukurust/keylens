import AppKit
import SwiftUI
import XCTest
@testable import KeyLensCore

@MainActor
final class PermissionGuideTests: XCTestCase {
    func testSystemUIHandoffPrecedesRequestAndSettingsLaunch() {
        let (defaults, suite) = makeIsolatedDefaults()
        defer { defaults.removePersistentDomain(forName: suite) }
        let permission = StaticInputMonitoringPermission(status: .unknown)
        let model = AppModel(defaults: defaults, permission: permission, previewMode: true)
        let controls = GuideControls(model: model) {}
        var events: [String] = []
        controls.yieldToSystem = { events.append("yield-\(permission.requestCount)") }
        controls.openSettings = { events.append("settings"); return true }
        controls.perform(.primary)
        controls.perform(.alternative)
        permission.status = .denied
        model.checkGuidePermission()
        controls.perform(.primary)
        XCTAssertEqual(events, ["yield-0", "yield-1", "settings", "yield-1", "settings"])
        XCTAssertEqual(permission.requestCount, 1)
    }

    func testReopenContinuesGuideWithoutRaisingItDuringPoll() throws {
        let (defaults, suite) = makeIsolatedDefaults()
        defer { defaults.removePersistentDomain(forName: suite) }
        let permission = StaticInputMonitoringPermission(status: .denied)
        let model = AppModel(defaults: defaults, permission: permission, keyboardMonitor: NoopKeyboardMonitor(),
                             rawHIDTransport: MockRawHIDTransport(), karabinerFileURL: nil,
                             cornixReportCounter: MockCornixKeyboardReportCounter())
        let controller = PermissionGuideWindowController.shared
        controller.show(model: model)
        defer { controller.close() }
        let panel = try XCTUnwrap(controller.window as? PermissionPanel)
        let controls = try XCTUnwrap(panel.controls)
        XCTAssertEqual(panel.level, .normal)
        controls.openSettings = { true }
        controls.showSettings()
        let before = panel.orderedIndex
        model.checkGuidePermission()
        XCTAssertEqual(panel.orderedIndex, before)
        XCTAssertEqual(ReopenDestination.resolve(for: model), .permissionGuide)
        XCTAssertEqual(controls.step, .permission)
        permission.status = .granted
        XCTAssertEqual(ReopenDestination.resolve(for: model), .permissionGuide)
        XCTAssertEqual(controls.step, .test)
        XCTAssertEqual(panel.orderedIndex, before)
        XCTAssertEqual(permission.requestCount, 0)
        controller.close()
        XCTAssertEqual(ReopenDestination.resolve(for: model), .settings)
    }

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
        XCTAssertTrue(try press(36))
        XCTAssertTrue(try press(49))
        XCTAssertEqual(controls.step, .test)
        XCTAssertEqual(closed, 0)
        XCTAssertTrue(try press(48))
        XCTAssertEqual(controls.focus, .help)
        XCTAssertTrue(try press(124))
        XCTAssertEqual(controls.focus, .later)
        XCTAssertTrue(try press(36))
        XCTAssertEqual(controls.step, .options)
        XCTAssertTrue(try press(53))
        XCTAssertEqual(closed, 1)
        permission.status = .denied
        model.checkGuidePermission()
        XCTAssertFalse(model.isPermissionGranted)
        XCTAssertEqual(monitor.startCount, 1)
    }

    func testLaunchAfterRestartAndSkip() {
        let (defaults, suite) = makeIsolatedDefaults()
        defer { defaults.removePersistentDomain(forName: suite) }
        XCTAssertFalse(GuideLaunch.shouldPresent(defaults: defaults, granted: true))
        XCTAssertTrue(GuideLaunch.shouldPresent(defaults: defaults, granted: false))
        defaults.set(true, forKey: GuideLaunch.pending)
        XCTAssertTrue(GuideLaunch.shouldPresent(defaults: defaults, granted: true))
        defaults.set(false, forKey: GuideLaunch.pending)
        XCTAssertFalse(GuideLaunch.shouldPresent(defaults: defaults, granted: false))
    }

    func testPositionThemeAndCornixRecovery() throws {
        let (defaults, suite) = makeIsolatedDefaults()
        defer { defaults.removePersistentDomain(forName: suite) }
        let model = AppModel(defaults: defaults, permission: StaticInputMonitoringPermission(status: .granted),
                             keyboardMonitor: NoopKeyboardMonitor(), rawHIDTransport: MockRawHIDTransport(),
                             fadeScheduler: ManualFadeScheduler(), karabinerFileURL: nil,
                             cornixReportCounter: MockCornixKeyboardReportCounter())
        model.start()
        defer { model.stop() }
        let controls = GuideControls(model: model) {}
        controls.perform(.later)
        let panel = PanelController(model: model, positionStore: model.positionStore)
        model.attachPanelController(panel)
        controls.perform(.theme)
        XCTAssertEqual(panel.panel.appearance?.name, .aqua)
        controls.perform(.theme)
        XCTAssertEqual(panel.panel.appearance?.name, .darkAqua)
        controls.perform(.theme)
        XCTAssertNil(panel.panel.appearance)
        controls.perform(.position)
        XCTAssertTrue(model.positionStore.hasStoredPosition)
        controls.perform(.position)
        XCTAssertFalse(model.positionStore.hasStoredPosition)
        model.panelController = nil
        model.layoutSelection = .cornixLP42
        model.vialRawHIDEnabled = true
        controls.perform(.back)
        model.guideShiftPressed.send()
        controls.perform(.help)
        XCTAssertEqual(controls.actions.first, .reconnect)
        controls.perform(.reconnect)
        XCTAssertEqual(controls.step, .test)
        XCTAssertFalse(controls.received)
    }

    func testShiftRecoveryAndOptions() throws {
        let (defaults, suite) = makeIsolatedDefaults()
        defer { defaults.removePersistentDomain(forName: suite) }
        let permission = StaticInputMonitoringPermission(status: .unknown)
        let monitor = NoopKeyboardMonitor()
        let model = AppModel(defaults: defaults, permission: permission, keyboardMonitor: monitor,
                             rawHIDTransport: MockRawHIDTransport(), fadeScheduler: ManualFadeScheduler(),
                             karabinerFileURL: nil, cornixReportCounter: MockCornixKeyboardReportCounter())
        model.start()
        defer { model.stop() }
        var closed = false
        let controls = GuideControls(model: model) { closed = true }
        func capture(_ name: String) throws {
            guard let directory = ProcessInfo.processInfo.environment["KEYLENS_GUIDE_SCREENSHOTS"] else { return }
            for dark in [false, true] {
                let host = NSHostingView(rootView: PermissionGuideView(controls: controls))
                host.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
                host.frame = NSRect(origin: .zero, size: PermissionGuideView.size)
                host.layoutSubtreeIfNeeded()
                host.displayIfNeeded()
                let rep = try XCTUnwrap(host.bitmapImageRepForCachingDisplay(in: host.bounds))
                host.cacheDisplay(in: host.bounds, to: rep)
                let data = try XCTUnwrap(rep.representation(using: .png, properties: [:]))
                try data.write(to: URL(fileURLWithPath: directory)
                    .appendingPathComponent(name + (dark ? "-dark.png" : "-light.png")))
            }
        }
        func key(_ usage: UInt32, down: Bool = true) {
            monitor.onEvent?(KeyboardHIDEvent(device: HIDDeviceInfo(vendorID: 1, productID: 2,
                productName: "Test", transport: "USB"), usagePage: 7, usage: usage,
                value: down ? 1 : 0, isDown: down))
        }
        try capture("01-permission")
        permission.status = .denied
        model.refreshPermissions()
        controls.perform(.refresh)
        try capture("02-denied")
        permission.status = .granted
        model.refreshPermissions()
        key(40)
        key(44)
        key(225, down: false)
        XCTAssertFalse(controls.received)
        try capture("03-wait")
        controls.perform(.help)
        XCTAssertEqual(controls.actions.first, .restart)
        controls.perform(.restart)
        XCTAssertEqual(monitor.startCount, 2)
        XCTAssertTrue(controls.restarted)
        controls.perform(.help)
        try capture("04-restart")
        key(225)
        XCTAssertEqual(model.keyPresentation(for: "lshift")?.isPressed, true)
        XCTAssertTrue(model.isOverlayShown)
        XCTAssertTrue(controls.received)
        XCTAssertEqual(controls.step, .test)
        XCTAssertFalse(closed)
        try capture("05-detected")
        key(225, down: false)
        model.positionStore.persist(origin: .zero, screenID: "test")
        controls.perform(.help)
        XCTAssertEqual(controls.actions.first, .reset)
        try capture("06-position")
        controls.perform(.reset)
        XCTAssertFalse(model.positionStore.hasStoredPosition)
        XCTAssertFalse(controls.received)
        controls.perform(.primary)
        XCTAssertEqual(controls.step, .test)
        key(229)
        XCTAssertEqual(model.keyPresentation(for: "rshift")?.isPressed, true)
        controls.perform(.primary)
        XCTAssertEqual(controls.step, .options)
        controls.perform(.theme)
        XCTAssertEqual(model.overlayTheme, .light)
        controls.perform(.layout)
        XCTAssertEqual(model.layoutSelection, .standardUS)
        try capture("07-options")
        controls.perform(.primary)
        try capture("08-menu")
        XCTAssertEqual(controls.step, .menu)
        controls.perform(.finish)
        XCTAssertTrue(closed)
        let reopened = GuideControls(model: model) {}
        XCTAssertFalse(reopened.received)
        permission.status = .denied
        model.refreshPermissions()
        XCTAssertFalse(controls.received)
        XCTAssertEqual(controls.step, .permission)
    }
}
