import AppKit
import Combine
import Foundation
import UniformTypeIdentifiers

/// Owns the explicit menu bar status item. KeyLens deliberately uses an
/// AppKit `NSStatusItem` instead of SwiftUI's `MenuBarExtra` so the menu bar
/// icon does not depend on SwiftUI scene/activation-policy timing once the
/// bundle is registered as a regular app (`LSUIElement=false`) and switched
/// to `.accessory` at launch.
@MainActor
public final class StatusBarController: NSObject, NSMenuDelegate {
    public let statusItem: NSStatusItem
    private let menu = NSMenu()
    private let model: AppModel
    private var privacyObserver: AnyCancellable?
    private var menuBuilder: StatusMenuBuilder?

    public init(model: AppModel) {
        self.model = model
        self.statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        super.init()
        privacyObserver = model.$isPaused.combineLatest(model.$automaticSuppression)
            .sink { [weak self] paused, reason in
                self?.configureButton(status: paused ? "一時停止中" : reason)
            }
        menu.delegate = self
        menu.autoenablesItems = false
        let builder = StatusMenuBuilder(model: model)
        menuBuilder = builder
        builder.rebuild(menu)
        statusItem.menu = menu
    }

    public func invalidate() {
        NSStatusBar.system.removeStatusItem(statusItem)
    }

    private func configureButton(status: String?) {
        guard let button = statusItem.button else { return }
        let image = status.flatMap { NSImage(systemSymbolName: "pause.circle.fill", accessibilityDescription: $0) }
            ?? BrandAssets.menuBarImage()
        image.isTemplate = true
        button.image = image
        button.imagePosition = .imageOnly
        button.imageScaling = .scaleProportionallyDown
        button.toolTip = status.map { "KeyLens — " + $0 } ?? "KeyLens"
        button.setAccessibilityLabel(button.toolTip)
    }

    public func menuNeedsUpdate(_ menu: NSMenu) {
        model.refreshPermissions()
        menuBuilder?.rebuild(menu)
    }

    /// Snapshot of the live status item state for launch smoke diagnostics.
    public func diagnostics() -> [String: Any] {
        let button = statusItem.button
        let image = button?.image
        let frame = button?.window?.frame ?? .zero
        return [
            "overlayShown": model.isOverlayShown,
            "inputMonitoring": model.inputMonitoringStatus.rawValue,
            "hasStatusItem": true,
            "isVisible": statusItem.isVisible,
            "hasButton": button != nil,
            "hasImage": image != nil && !(image?.representations.isEmpty ?? true),
            "imageWidth": Double(image?.size.width ?? 0),
            "imageHeight": Double(image?.size.height ?? 0),
            "isTemplate": image?.isTemplate ?? false,
            "buttonWindowAttached": button?.window != nil,
            "buttonWindowVisible": button?.window?.isVisible ?? false,
            "buttonWindowFrame": [
                Double(frame.origin.x),
                Double(frame.origin.y),
                Double(frame.size.width),
                Double(frame.size.height)
            ],
            "menuItemCount": statusItem.menu?.items.count ?? 0,
            "menuTitles": (statusItem.menu?.items ?? []).map(\.title).filter { !$0.isEmpty }
        ]
    }
}

/// Builds the native `NSMenu` that mirrors the previous SwiftUI `MenuBarView`
/// content. Rebuilt on every menu opening so labels, checkmarks, and dynamic
/// diagnostics always reflect the current `AppModel` state.
@MainActor
public final class StatusMenuBuilder: NSObject {
    private final class MenuItemAction {
        let handler: () -> Void

        init(_ handler: @escaping () -> Void) {
            self.handler = handler
        }
    }

    private let model: AppModel

    public init(model: AppModel) {
        self.model = model
    }

    public func rebuild(_ menu: NSMenu) {
        model.refreshPrivacy()
        menu.removeAllItems()
        menu.autoenablesItems = false

        let pause = actionItem(model.isPaused ? "打鍵表示を再開" : "打鍵表示を一時停止") { [weak model] in
            model?.isPaused.toggle()
        }
        pause.image = NSImage(systemSymbolName: model.isPaused ? "play.fill" : "pause.fill", accessibilityDescription: nil)
        menu.addItem(pause)
        let pauseLabel = model.pauseShortcutUnavailable ? "ショートカット未登録" : model.pauseShortcut.spec.displayString
        menu.addItem(infoItem(model.privacyStatus + "  ·  " + pauseLabel))
        menu.addItem(.separator())

        if !model.isPermissionGranted {
            menu.addItem(infoItem("入力監視が未許可です"))
            menu.addItem(actionItem("権限の案内を表示…") { [weak self] in
                guard let self else { return }
                PermissionGuideWindowController.shared.show(model: self.model)
            })
            if model.inputMonitoringStatus == .unknown {
                menu.addItem(actionItem("許可をリクエスト") { [weak self] in
                    guard let self else { return }
                    PermissionGuideWindowController.shared.show(model: self.model, action: .primary)
                })
            }
            menu.addItem(actionItem("システム設定を開く（入力監視）") { [weak self] in
                guard let self else { return }
                PermissionGuideWindowController.shared.show(model: self.model, action: .settings)
            })
            menu.addItem(.separator())
        }

        menu.addItem(infoItem("KeyLens — \(model.activeLayoutDisplayName)"))
        menu.addItem(infoItem("レイヤー: \(model.currentLayerDisplayText)"))
        if let device = model.activeDeviceName {
            menu.addItem(infoItem("デバイス: \(device)"))
        }

        menu.addItem(actionItem("設定…", keyEquivalent: ",", modifiers: .command) { [weak self] in
            guard let self else { return }
            SettingsWindowController.shared.show(model: self.model, tab: .general)
        })
        menu.addItem(actionItem("表示を試す", enabled: !model.isInputSuppressed && !model.positionAdjustmentEnabled) { [weak self] in
            guard let model = self?.model else { return }
            model.refreshPrivacy()
            guard !model.isInputSuppressed, !model.positionAdjustmentEnabled else { return }
            model.fadeController.showBriefly()
        })

        let adjustmentItem = actionItem(
            "表示位置を調整（ドラッグで移動）",
            isOn: model.positionAdjustmentEnabled
        ) { [weak self] in
            self?.model.positionAdjustmentEnabled.toggle()
        }
        menu.addItem(adjustmentItem)
        menu.addItem(actionItem("画面下部中央へリセット") { [weak self] in
            self?.model.resetPositionToDefault()
        })
        if model.positionAdjustmentEnabled {
            menu.addItem(infoItem("位置調整中: OFF に戻すと座標を保存します"))
        }

        let layoutMenu = NSMenu()
        layoutMenu.autoenablesItems = false
        for selection in LayoutSelection.allCases {
            let item = actionItem(
                selection.displayName,
                isOn: model.layoutSelection == selection
            ) { [weak self] in
                self?.model.layoutSelection = selection
            }
            layoutMenu.addItem(item)
        }
        menu.addItem(submenuItem("レイアウト: \(model.layoutSelection.displayName)", submenu: layoutMenu))

        if model.recommendsAutomaticLayoutForVial {
            menu.addItem(infoItem("Vial Raw HID 連携 ON: レイアウトが標準キーボードのため Cornix LP を自動判定しません"))
            menu.addItem(actionItem("レイアウトを自動判定に切り替える") { [weak self] in
                self?.model.layoutSelection = .automatic
            })
        }

        let layerMenu = NSMenu()
        layerMenu.autoenablesItems = false
        let layerCount = max(1, model.layerCount)
        layerMenu.addItem(actionItem(
            "前のレイヤー  \(shortcut(.previousLayer))",
            enabled: model.layerCount > 1
        ) { [weak self] in
            self?.model.selectPreviousManualLayer()
        })
        layerMenu.addItem(actionItem(
            "次のレイヤー  \(shortcut(.nextLayer))",
            enabled: model.layerCount > 1
        ) { [weak self] in
            self?.model.selectNextManualLayer()
        })
        layerMenu.addItem(.separator())
        for index in 0..<layerCount {
            layerMenu.addItem(actionItem("Layer \(index)", isOn: model.manualLayerIndex == index) { [weak self] in
                self?.model.selectManualLayer(index)
            })
        }
        menu.addItem(submenuItem(
            "手動レイヤー: \(model.manualLayerIndex)（全 \(layerCount) レイヤー）",
            submenu: layerMenu
        ))

        let fadeMenu = NSMenu()
        fadeMenu.autoenablesItems = false
        for option in FadeDelayOption.allCases {
            let item = actionItem(
                option.displayName,
                isOn: abs(model.fadeOutDelay - option.rawValue) < 0.001
            ) { [weak self] in
                self?.model.setFadeOutDelay(option.rawValue)
            }
            fadeMenu.addItem(item)
        }
        menu.addItem(submenuItem(
            "フェードアウト時間: \(String(format: "%.1f", model.fadeOutDelay)) 秒",
            submenu: fadeMenu
        ))

        menu.addItem(actionItem(
            "F13〜F19 を Layer 1〜7 に割当",
            isOn: model.fallbackFnLayerEnabled
        ) { [weak self] in
            self?.model.fallbackFnLayerEnabled.toggle()
        })

        menu.addItem(.separator())

        menu.addItem(actionItem(
            "Vial Raw HID 連携（\(shortcut(.toggleCornixHIDMonitoring))）",
            isOn: model.vialRawHIDEnabled
        ) { [weak self] in
            self?.model.vialRawHIDEnabled.toggle()
        })
        if model.vialRawHIDEnabled {
            menu.addItem(actionItem("Raw HID を再接続（Vial 再取得）") { [weak self] in
                self?.model.retryRawHIDConnection()
            })
            menu.addItem(actionItem("Vial キーマップ (.vil) を読み込む…") { [weak self] in
                self?.presentVialOpenPanel()
            })
            menu.addItem(actionItem("内蔵 Vial レイヤーに戻す") { [weak self] in
                self?.model.restoreBundledVialKeymap()
            })
            menu.addItem(infoItem(model.rawHIDStatusText))
            menu.addItem(infoItem("Vial 物理配置: \(model.vialLayoutSourceText)"))
            menu.addItem(infoItem("Vial 診断: \(model.rawHIDDiagnosticsText)"))
            menu.addItem(infoItem(model.cornixReportDiagnosticsText))
        } else {
            menu.addItem(infoItem("Vial Raw HID 連携: OFF（Raw HID を開かず標準入力のみ使用）"))
        }

        menu.addItem(actionItem(
            "Karabiner-Elements 連携",
            isOn: model.karabinerIntegrationEnabled
        ) { [weak self] in
            self?.model.karabinerIntegrationEnabled.toggle()
        })
        if model.karabinerIntegrationEnabled {
            menu.addItem(actionItem("Karabiner 設定を再読み込み") { [weak self] in
                self?.model.reloadKarabinerConfig()
            })
            menu.addItem(infoItem(model.karabinerStatusText))
        } else {
            menu.addItem(infoItem("Karabiner-Elements 連携: OFF（karabiner.json を読込・監視しません）"))
        }

        menu.addItem(actionItem("カスタムバインディング JSON を読み込む…") { [weak self] in
            self?.presentCustomLayoutOpenPanel()
        })
        if model.activeLayoutID == .custom || model.customLayoutName != nil {
            menu.addItem(actionItem("標準 JIS に戻す（カスタム解除）") { [weak self] in
                self?.model.resetCustomLayout()
            })
        }

        menu.addItem(.separator())

        menu.addItem(actionItem("入力監視を再開始（許可後・反応なし時）") { [weak self] in
            self?.model.restartInputMonitoring()
        })

        let diagnosticsMenu = NSMenu()
        diagnosticsMenu.autoenablesItems = false
        diagnosticsMenu.addItem(infoItem("入力監視: \(permissionStatusText)"))
        diagnosticsMenu.addItem(infoItem("HID: \(model.hidMonitorStatusText)"))
        diagnosticsMenu.addItem(infoItem(model.rawHIDStatusText))
        diagnosticsMenu.addItem(infoItem("Vial キーマップ: \(model.vialSourceText)"))
        diagnosticsMenu.addItem(infoItem("Vial 物理配置: \(model.vialLayoutSourceText)"))
        diagnosticsMenu.addItem(infoItem(model.karabinerStatusText))
        diagnosticsMenu.addItem(infoItem(model.cornixReportDiagnosticsText))
        diagnosticsMenu.addItem(infoItem(model.keyboardSourceStatusText))
        diagnosticsMenu.addItem(infoItem(model.lastKeyboardInputDiagnosticsText))
        diagnosticsMenu.addItem(infoItem("ショートカット: \(model.hotKeyStatusText)"))
        if let error = model.lastErrorMessage {
            diagnosticsMenu.addItem(infoItem("注意: \(error)"))
        }
        menu.addItem(submenuItem("状態と診断", submenu: diagnosticsMenu))

        menu.addItem(actionItem(model.isPermissionGranted ? "初回案内を開く…" : "権限と入力監視について…") { [weak self] in
            guard let self else { return }
            PermissionGuideWindowController.shared.show(model: self.model)
        })
        menu.addItem(actionItem("このアプリについて…") { [weak self] in
            guard let self else { return }
            SettingsWindowController.shared.show(model: self.model, tab: .about)
        })

        menu.addItem(.separator())

        menu.addItem(actionItem("終了", keyEquivalent: "q", modifiers: .command) {
            NSApp.terminate(nil)
        })
    }

    /// Invokes an item's handler directly (used by unit tests).
    public func activate(_ item: NSMenuItem) {
        (item.representedObject as? MenuItemAction)?.handler()
    }

    /// Finds a top-level menu item by its exact title (used by unit tests).
    public func item(in menu: NSMenu, title: String) -> NSMenuItem? {
        menu.items.first { $0.title == title }
    }

    // MARK: - Item helpers

    private var permissionStatusText: String {
        switch model.inputMonitoringStatus {
        case .granted: return "許可済み"
        case .denied: return "未許可（拒否）"
        case .unknown: return "未確認"
        }
    }

    private func shortcut(_ action: HotKeyAction) -> String {
        HotKeyCatalog.spec(forAction: action)?.displayString ?? ""
    }

    private func infoItem(_ title: String) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: nil, keyEquivalent: "")
        item.isEnabled = false
        return item
    }

    private func actionItem(
        _ title: String,
        keyEquivalent: String = "",
        modifiers: NSEvent.ModifierFlags = [],
        isOn: Bool = false,
        enabled: Bool = true,
        handler: @escaping () -> Void
    ) -> NSMenuItem {
        let item = NSMenuItem(
            title: title,
            action: #selector(performMenuItem(_:)),
            keyEquivalent: keyEquivalent
        )
        item.target = self
        if !keyEquivalent.isEmpty {
            item.keyEquivalentModifierMask = modifiers
        }
        item.isEnabled = enabled
        item.state = isOn ? .on : .off
        item.representedObject = MenuItemAction(handler)
        return item
    }

    private func submenuItem(_ title: String, submenu: NSMenu) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: nil, keyEquivalent: "")
        item.isEnabled = true
        item.submenu = submenu
        return item
    }

    @objc private func performMenuItem(_ sender: NSMenuItem) {
        activate(sender)
    }

    // MARK: - File panels

    private func presentVialOpenPanel() {
        let panel = NSOpenPanel()
        panel.title = "Vial キーマップ (.vil) を選択"
        panel.message = "Vial からエクスポートした .vil（JSON）ファイルを選択してください。ファイルは読み取り専用で参照します。"
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false
        panel.canChooseFiles = true
        var types: [UTType] = [.json]
        if let vil = UTType(filenameExtension: "vil") {
            types.append(vil)
        }
        panel.allowedContentTypes = types
        if panel.runModal() == .OK, let url = panel.url {
            do {
                try model.loadVialKeymap(from: url)
            } catch {
                model.reportVialLoadFailure(error)
            }
        }
    }

    private func presentCustomLayoutOpenPanel() {
        let panel = NSOpenPanel()
        panel.title = "カスタムバインディング JSON を選択"
        panel.message = "KeyLens のカスタムレイアウト JSON を選択してください。ファイルは読み取り専用で参照します。"
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false
        panel.canChooseFiles = true
        panel.allowedContentTypes = [.json]
        if panel.runModal() == .OK, let url = panel.url {
            do {
                try model.loadCustomLayout(from: url)
            } catch {
                model.reportCustomLayoutLoadFailure(error)
            }
        }
    }
}
