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

    func testNativeGuidePopupsAndMenuKeyboardOwnership() throws {
        let (defaults, suite) = makeIsolatedDefaults()
        defer { defaults.removePersistentDomain(forName: suite) }
        let model = AppModel(defaults: defaults, previewMode: true)
        model.checkGuidePermission()
        model.layoutSelection = .magicKeyboardJIS
        model.positionStore.persist(origin: .zero, screenID: "test")
        let controls = GuideControls(model: model) { XCTFail("Menu keys must not close the guide") }
        controls.perform(.later)
        let panel = PermissionPanel.make(controls: controls)
        defer { panel.close() }
        func popups(_ view: NSView) -> [NSPopUpButton] {
            if let popup = view as? NSPopUpButton { return [popup] }
            return view.subviews.flatMap { popups($0) }
        }
        let content = try XCTUnwrap(panel.contentView)
        content.layoutSubtreeIfNeeded()
        let buttons = popups(content)
        XCTAssertEqual(buttons.count, 3)
        let layout = try XCTUnwrap(buttons.first { $0.title == "Magic Keyboard (JIS)" })
        XCTAssertEqual(layout.itemTitles, controls.layouts.map(\.displayName))
        XCTAssertFalse(layout.itemTitles.contains(LayoutSelection.custom.displayName))
        XCTAssertGreaterThanOrEqual(layout.bounds.width, layout.intrinsicContentSize.width)
        let position = try XCTUnwrap(buttons.first { $0.title == "保存した位置" })
        XCTAssertEqual(position.itemTitles, ["保存した位置", "画面下部", "画面上部"])
        let theme = try XCTUnwrap(buttons.first { $0.title == "システムに合わせる" })
        XCTAssertEqual(theme.itemTitles, OverlayTheme.allCases.map(\.rawValue))
        layout.selectItem(withTitle: LayoutSelection.standardUS.displayName)
        XCTAssertTrue(layout.sendAction(layout.action, to: layout.target))
        XCTAssertEqual(model.layoutSelection, .standardUS)
        XCTAssertEqual(defaults.string(forKey: SettingsKey.layoutSelection), LayoutSelection.standardUS.rawValue)
        theme.selectItem(withTitle: "ダーク")
        XCTAssertTrue(theme.sendAction(theme.action, to: theme.target))
        XCTAssertEqual(model.overlayTheme, .dark)
        position.selectItem(withTitle: "画面下部")
        XCTAssertTrue(position.sendAction(position.action, to: position.target))
        XCTAssertEqual(controls.position, .bottom)
        XCTAssertFalse(model.positionStore.hasStoredPosition)
        XCTAssertEqual(controls.positions, [.bottom, .top])

        var opened = 0
        controls.openMenu[.layout] = { opened += 1 }
        func key(_ code: UInt16) throws -> Bool {
            try controls.handle(XCTUnwrap(NSEvent.keyEvent(with: .keyDown, location: .zero,
                modifierFlags: [], timestamp: 0, windowNumber: panel.windowNumber, context: nil,
                characters: "", charactersIgnoringModifiers: "", isARepeat: false, keyCode: code)))
        }
        XCTAssertTrue(try key(48))
        XCTAssertEqual(controls.focus, .layout)
        XCTAssertTrue(try key(125))
        XCTAssertTrue(try key(36))
        XCTAssertEqual(opened, 2)
        controls.trackingMenu = true
        for code: UInt16 in [48, 123, 124, 125, 126, 36, 53] { XCTAssertFalse(try key(code)) }
        XCTAssertEqual(controls.focus, .layout)
        XCTAssertEqual(controls.step, .options)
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
        model.overlayTheme = .light
        XCTAssertEqual(panel.panel.appearance?.name, .aqua)
        model.overlayTheme = .dark
        XCTAssertEqual(panel.panel.appearance?.name, .darkAqua)
        model.overlayTheme = .system
        XCTAssertNil(panel.panel.appearance)
        controls.selectPosition(.top)
        XCTAssertTrue(model.positionStore.hasStoredPosition)
        controls.selectPosition(.bottom)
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
        model.overlayTheme = .light
        XCTAssertEqual(model.overlayTheme, .light)
        model.layoutSelection = .standardUS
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
