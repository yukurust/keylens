import AppKit
import XCTest
@testable import KeyLensCore

@MainActor
final class PrivacyTests: XCTestCase {
    private func makeModel(_ defaults: UserDefaults, transport: MockRawHIDTransport = .init()) -> AppModel {
        AppModel(defaults: defaults, permission: StaticInputMonitoringPermission(status: .granted),
                 keyboardMonitor: NoopKeyboardMonitor(), rawHIDTransport: transport,
                 fadeScheduler: ManualFadeScheduler(), karabinerFileURL: nil,
                 cornixReportCounter: MockCornixKeyboardReportCounter())
    }

    private func press(_ usage: UInt32, down: Bool = true, repeated: Bool = false) -> KeyboardHIDEvent {
        KeyboardHIDEvent(device: .builtInMagicKeyboard, usagePage: 7, usage: usage,
                         value: down ? 1 : 0, isDown: down, isRepeat: repeated)
    }

    func testShortcutTogglesOnlyOnceUntilRelease() throws {
        let manager = GlobalHotKeyManager()
        var actions: [HotKeyAction] = []
        manager.onAction = { actions.append($0) }
        let index = try XCTUnwrap(HotKeyCatalog.specs.firstIndex { $0.action == .togglePause })
        for pressed in [true, true, false, true, false] {
            manager.dispatch(hotKeyID: UInt32(index + 1), pressed: pressed)
        }
        XCTAssertEqual(actions, [.togglePause, .togglePause])
    }

    func testMenuPauseClearsDragAndSurvivesRestart() throws {
        let (defaults, suite) = makeIsolatedDefaults()
        defer { defaults.removePersistentDomain(forName: suite) }
        let model = makeModel(defaults)
        let builder = StatusMenuBuilder(model: model)
        let menu = NSMenu()
        builder.rebuild(menu)
        let first = try XCTUnwrap(menu.items.first)
        XCTAssertEqual(first.title, "打鍵表示を一時停止")
        model.handleKeyboardEvent(press(4))
        model.positionAdjustmentEnabled = true
        XCTAssertTrue(model.isOverlayShown)
        XCTAssertEqual(model.lastKeyboardInputDiagnosticsText, "入力を検出しました")
        builder.activate(first)
        XCTAssertFalse(model.isOverlayShown)
        XCTAssertFalse(model.positionAdjustmentEnabled)
        XCTAssertFalse(model.presentations.contains(where: \.isPressed))
        XCTAssertFalse(model.fadeController.isPressed)
        XCTAssertFalse(model.hasReceivedKeyboardInput)
        model.handleKeyboardEvent(press(5))
        model.positionAdjustmentEnabled = true
        XCTAssertFalse(model.isOverlayShown)
        XCTAssertEqual(model.lastKeyboardInputDiagnosticsText, "最終入力: なし")
        model.pauseShortcut = .s
        let restored = makeModel(defaults)
        XCTAssertTrue(restored.isPaused)
        XCTAssertEqual(restored.pauseShortcut, .s)
        let restoredBuilder = StatusMenuBuilder(model: restored)
        restoredBuilder.rebuild(menu)
        XCTAssertEqual(menu.items.first?.title, "打鍵表示を再開")
        restoredBuilder.activate(try XCTUnwrap(menu.items.first))
        restored.handleKeyboardEvent(press(4, repeated: true))
        restored.handleKeyboardEvent(press(4, down: false))
        XCTAssertFalse(restored.isOverlayShown)
        restored.handleKeyboardEvent(press(6))
        XCTAssertTrue(restored.isOverlayShown)
    }

    func testSecureAndExcludedContextsRespectManualPauseAndModifierFilter() {
        let (defaults, suite) = makeIsolatedDefaults()
        defer { defaults.removePersistentDomain(forName: suite) }
        let model = makeModel(defaults)
        var context = InputContext(secure: false, bundleID: "example.normal")
        model.inputContext = { context }
        model.excludedApps = ["example.private"]
        model.handleKeyboardEvent(press(4))
        context = InputContext(secure: true, bundleID: "example.normal")
        model.refreshPrivacy()
        XCTAssertFalse(model.isOverlayShown)
        context = InputContext(secure: false, bundleID: "example.private")
        model.handleKeyboardEvent(press(4))
        XCTAssertFalse(model.isOverlayShown)
        model.isPaused = true
        context = InputContext(secure: false, bundleID: "example.normal")
        model.handleKeyboardEvent(press(5))
        XCTAssertFalse(model.isOverlayShown)
        model.isPaused = false
        model.modifiersOnly = true
        model.handleKeyboardEvent(press(5))
        XCTAssertFalse(model.isOverlayShown)
        model.handleKeyboardEvent(press(0xE1))
        XCTAssertTrue(model.isOverlayShown)
        XCTAssertTrue(model.presentations.contains(where: \.isPressed))
        XCTAssertTrue(makeModel(defaults).modifiersOnly)
        XCTAssertEqual(makeModel(defaults).excludedApps, ["example.private"])
    }

    func testRawReconnectCannotWakePausedOverlay() {
        let (defaults, suite) = makeIsolatedDefaults()
        defer { defaults.removePersistentDomain(forName: suite) }
        let transport = MockRawHIDTransport()
        let model = makeModel(defaults, transport: transport)
        model.layoutSelection = .cornixLP42
        model.vialRawHIDEnabled = true
        model.start()
        defer { model.stop() }
        transport.simulateConnect(.cornixLP)
        let thumb: Set<MatrixPosition> = [.init(row: 7, col: 5)]
        model.handleRawMatrixUpdate(thumb)
        XCTAssertTrue(model.isOverlayShown)
        model.isPaused = true
        transport.simulateDisconnect()
        transport.simulateConnect(.cornixLP)
        model.handleRawMatrixUpdate(thumb)
        XCTAssertFalse(model.rawHIDService.isPollingActive)
        XCTAssertFalse(model.isOverlayShown)
        XCTAssertFalse(model.presentations.contains(where: \.isPressed))
        model.isPaused = false
        XCTAssertFalse(model.isOverlayShown)
        model.modifiersOnly = true
        model.handleRawMatrixUpdate(thumb)
        XCTAssertFalse(model.isOverlayShown)
    }

    func testPrivacyClearsGuideAndRejectsPreviouslyEnabledMenuItem() throws {
        let (defaults, suite) = makeIsolatedDefaults()
        defer { defaults.removePersistentDomain(forName: suite) }
        let model = makeModel(defaults)
        let guide = GuideControls(model: model) {}
        let builder = StatusMenuBuilder(model: model)
        let menu = NSMenu()
        builder.rebuild(menu)
        XCTAssertEqual(menu.items.filter { $0.title.hasPrefix("表示を試す") }.count, 1)
        let item = try XCTUnwrap(menu.item(withTitle: "表示を試す"))
        for manual in [true, false] {
            model.handleKeyboardEvent(press(0xE1))
            XCTAssertTrue(guide.received)
            if manual { model.isPaused = true }
            else { model.automaticSuppression = "セキュア入力中" }
            model.guideShiftPressed.send()
            XCTAssertFalse(guide.received)
            XCTAssertEqual(guide.actions, [.later, .close])
            builder.activate(item)
            XCTAssertFalse(model.fadeController.isOverlayVisible)
            builder.rebuild(menu)
            XCTAssertEqual(menu.item(withTitle: "表示を試す")?.isEnabled, false)
            model.isPaused = false
            model.automaticSuppression = nil
            XCTAssertFalse(guide.received)
        }
    }

    func testProtectedCornixHoldCannotReactivateAfterResume() async throws {
        let (defaults, suite) = makeIsolatedDefaults()
        defer { defaults.removePersistentDomain(forName: suite) }
        let transport = MockRawHIDTransport()
        let model = makeModel(defaults, transport: transport)
        model.layoutSelection = .cornixLP42
        model.vialRawHIDEnabled = true
        model.start()
        defer { model.stop() }
        transport.simulateConnect(.cornixLP)
        model.handleRawMatrixUpdate([.init(row: 7, col: 5)])
        XCTAssertTrue(model.fadeController.isPressed)
        model.automaticSuppression = "除外アプリを使用中"
        model.automaticSuppression = nil
        try await Task.sleep(for: .milliseconds(300))
        XCTAssertEqual(model.layerStatus.index, 0)
        XCTAssertFalse(model.fadeController.isPressed)
        XCTAssertFalse(model.isOverlayShown)
        XCTAssertFalse(model.presentations.contains(where: \.isPressed))
    }

    func testPausedExampleUsesManualConfigurationWithoutWakingPanel() {
        let (defaults, suite) = makeIsolatedDefaults()
        defer { defaults.removePersistentDomain(forName: suite) }
        let model = makeModel(defaults)
        model.layoutSelection = .cornixLP42
        model.selectManualLayer(1)
        model.overlayTheme = .dark
        model.setFadeOutDelay(2)
        let example = KeyboardExample(preset: model.currentPreset, keymap: model.currentCornixKeymap(),
                                      layer: model.manualLayerIndex)
        XCTAssertEqual(example.keys.map(\.mainLabel), model.presentations.map(\.mainLabel))
        model.isPaused = true
        XCTAssertTrue(example.presentations(pressed: example.sequence.first).contains(where: \.isPressed))
        XCTAssertEqual(makeModel(defaults).overlayTheme, .dark)
        XCTAssertEqual(model.fadeController.delay, model.fadeOutDelay)
        XCTAssertFalse(model.isOverlayShown)
        XCTAssertFalse(model.hasReceivedKeyboardInput)
    }
}
