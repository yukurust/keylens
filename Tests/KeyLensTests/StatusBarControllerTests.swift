import AppKit
import XCTest
@testable import KeyLensCore

/// Regression tests for the explicit AppKit NSStatusItem menu. The menu bar
/// icon and its native menu must stay available after moving the bundle to
/// LSUIElement=false + runtime accessory activation policy.
@MainActor
final class StatusBarControllerTests: XCTestCase {
    private func makeModel(
        permissionStatus: InputMonitoringAuthorization = .granted
    ) -> (model: AppModel, defaults: UserDefaults, suite: String) {
        let (defaults, suite) = makeIsolatedDefaults()
        let model = AppModel(
            defaults: defaults,
            permission: StaticInputMonitoringPermission(status: permissionStatus),
            keyboardMonitor: NoopKeyboardMonitor(),
            rawHIDTransport: MockRawHIDTransport(),
            fadeScheduler: ManualFadeScheduler(),
            karabinerFileURL: nil,
            previewMode: false,
            sourceProbeDelay: 0.01
        )
        return (model, defaults, suite)
    }

    func testMenuExposesExpectedItemsAndShortcuts() {
        let (model, defaults, suite) = makeModel()
        defer {
            model.stop()
            defaults.removePersistentDomain(forName: suite)
        }
        let builder = StatusMenuBuilder(model: model)
        let menu = NSMenu()
        builder.rebuild(menu)
        let titles = menu.items.map(\.title)

        XCTAssertTrue(titles.contains("KeyLens — 標準キーボード (JIS)"))
        XCTAssertTrue(titles.contains("設定…"))
        XCTAssertTrue(titles.contains("このアプリについて…"))
        XCTAssertTrue(titles.contains("表示位置を調整（ドラッグで移動）"))
        XCTAssertTrue(titles.contains("画面下部中央へリセット"))
        XCTAssertTrue(titles.contains("レイアウト: 標準キーボード (JIS)"))
        XCTAssertTrue(titles.contains("手動レイヤー: 0（全 1 レイヤー）"))
        XCTAssertTrue(titles.contains("フェードアウト時間: 1.4 秒"))
        XCTAssertTrue(titles.contains("F13〜F19 を Layer 1〜7 に割当"))
        XCTAssertTrue(titles.contains("Vial Raw HID 連携（⌃⌥⌘H）"))
        XCTAssertTrue(titles.contains("Karabiner-Elements 連携"))
        XCTAssertTrue(titles.contains("カスタムバインディング JSON を読み込む…"))
        XCTAssertTrue(titles.contains("状態と診断"))
        XCTAssertTrue(titles.contains("権限と入力監視について…"))
        XCTAssertTrue(titles.contains("終了"))
        XCTAssertFalse(titles.contains("入力監視が未許可です"))

        let settings = builder.item(in: menu, title: "設定…")
        XCTAssertEqual(settings?.keyEquivalent, ",")
        XCTAssertEqual(settings?.keyEquivalentModifierMask.contains(.command), true)

        let quit = builder.item(in: menu, title: "終了")
        XCTAssertEqual(quit?.keyEquivalent, "q")
        XCTAssertEqual(quit?.keyEquivalentModifierMask.contains(.command), true)
    }

    func testMenuShowsPermissionSectionWhenInputMonitoringIsDenied() {
        let (model, defaults, suite) = makeModel(permissionStatus: .denied)
        defer {
            model.stop()
            defaults.removePersistentDomain(forName: suite)
        }
        let builder = StatusMenuBuilder(model: model)
        let menu = NSMenu()
        builder.rebuild(menu)
        let titles = menu.items.map(\.title)

        XCTAssertTrue(titles.contains("入力監視が未許可です"))
        XCTAssertFalse(titles.contains("許可をリクエスト"))
        XCTAssertTrue(titles.contains("システム設定を開く（入力監視）"))
        XCTAssertTrue(titles.contains("権限の案内を表示…"))
    }

    func testMenuActionsToggleSettingsAndLayoutSelection() {
        let (model, defaults, suite) = makeModel()
        defer {
            model.stop()
            defaults.removePersistentDomain(forName: suite)
        }
        let builder = StatusMenuBuilder(model: model)
        let menu = NSMenu()
        builder.rebuild(menu)

        let adjustment = try? XCTUnwrap(builder.item(in: menu, title: "表示位置を調整（ドラッグで移動）"))
        XCTAssertEqual(adjustment?.state, .off)
        if let adjustment {
            builder.activate(adjustment)
        }
        XCTAssertTrue(model.positionAdjustmentEnabled)
        builder.rebuild(menu)
        let adjustmentOn = builder.item(in: menu, title: "表示位置を調整（ドラッグで移動）")
        XCTAssertEqual(adjustmentOn?.state, .on)
        XCTAssertNotNil(builder.item(in: menu, title: "位置調整中: OFF に戻すと座標を保存します"))

        let layoutItem = builder.item(in: menu, title: "レイアウト: 標準キーボード (JIS)")
        let layoutMenu = layoutItem?.submenu
        let usItem = layoutMenu?.items.first { $0.title == "標準キーボード (US)" }
        if let usItem {
            builder.activate(usItem)
        }
        XCTAssertEqual(model.layoutSelection, .standardUS)
        builder.rebuild(menu)
        XCTAssertNotNil(builder.item(in: menu, title: "レイアウト: 標準キーボード (US)"))

        let fadeItem = builder.item(in: menu, title: "フェードアウト時間: 1.4 秒")
        let fadeMenu = fadeItem?.submenu
        let threeSeconds = fadeMenu?.items.first { $0.title == "3.0 秒" }
        if let threeSeconds {
            builder.activate(threeSeconds)
        }
        XCTAssertEqual(model.fadeOutDelay, 3.0, accuracy: 0.0001)
        builder.rebuild(menu)
        XCTAssertNotNil(builder.item(in: menu, title: "フェードアウト時間: 3.0 秒"))
    }
}
