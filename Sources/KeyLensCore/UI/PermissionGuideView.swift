import AppKit
import SwiftUI

public struct PermissionGuideView: View {
    static let size = CGSize(width: 510, height: 510)
    @ObservedObject private var model: AppModel
    @ObservedObject private var controls: GuideControls
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private var unknown: Bool { model.inputMonitoringStatus == .unknown }

    public init(model: AppModel, onClose: @escaping () -> Void) {
        self.init(controls: GuideControls(model: model, onClose: onClose))
    }

    init(controls: GuideControls) {
        self.controls = controls
        self.model = controls.model
    }

    private var stage: Int {
        switch controls.step {
        case .permission: 1
        case .test, .recovery: 2
        case .options: 3
        case .menu: 4
        }
    }

    public var body: some View {
        VStack(spacing: controls.step == .permission ? 9 : 14) {
            HStack {
                BrandMark(size: 32)
                Text("KeyLens").font(.headline)
                Spacer()
                ForEach(1...4, id: \.self) { index in
                    Capsule().fill(.primary.opacity(index <= stage ? 0.8 : 0.14))
                        .frame(width: 18, height: 4)
                }
                Text("\(stage) / 4").font(.caption.monospacedDigit()).foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
            switch controls.step {
            case .permission: permission
            case .test where model.isInputSuppressed, .recovery where model.isInputSuppressed:
                title(model.privacyStatus)
                Text("打鍵表示が再開すると Shift を確認できます。")
                button(.later, "確認をスキップ")
            case .test: test
            case .recovery: recovery
            case .options: options
            case .menu: menu
            }
            Spacer(minLength: 0)
            Divider()
            HStack {
                Image(nsImage: BrandAssets.menuBarImage())
                Text("メニューバーから案内を開き直せます。")
                Spacer()
                button(.close, controls.step == .menu ? "閉じる" : "あとで設定")
            }
            .foregroundStyle(.secondary).font(.callout)
        }
        .padding(.horizontal, 30).padding(.vertical, 22)
        .frame(width: Self.size.width, height: Self.size.height)
        .buttonStyle(.plain)
        .background(alignment: .top) {
            BrandPalette.rainbowGradient.opacity(0.17)
                .mask(LinearGradient(colors: [.white, .clear], startPoint: .top, endPoint: .bottom))
                .frame(height: 190)
        }
        .background { BrandPalette.windowBackground.opacity(0.84).gesture(WindowDragGesture()) }
        .clipShape(RoundedRectangle(cornerRadius: 28, style: .continuous))
    }

    private func title(_ text: String) -> some View {
        Text(text).font(.system(size: 23, weight: .bold, design: .rounded))
            .accessibilityAddTraits(.isHeader)
    }

    private func card<Content: View>(@ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 8, content: content)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(16)
            .background(.primary.opacity(0.05), in: RoundedRectangle(cornerRadius: 17))
            .overlay(RoundedRectangle(cornerRadius: 17).stroke(.primary.opacity(0.09)))
    }

    private func button(_ action: GuideAction, _ text: String, prominent: Bool = false) -> some View {
        Button { controls.perform(action) } label: {
            Text(text).fontWeight(.medium)
                .frame(maxWidth: prominent ? .infinity : nil, minHeight: prominent ? 40 : 21)
                .foregroundStyle(prominent ? BrandPalette.primaryButtonForeground : Color.primary)
                .background(prominent ? BrandPalette.primaryButtonBackground : Color.clear, in: Capsule())
                .contentShape(Rectangle())
        }.overlay(ring(action))
    }

    private func ring(_ action: GuideAction) -> some View {
        Capsule().stroke(Color.accentColor, lineWidth: 3)
            .padding(-4).opacity(controls.focus == action ? 1 : 0)
            .allowsHitTesting(false)
    }

    @ViewBuilder private var permission: some View {
        title("押したキーが画面で光ります")
        TimelineView(.animation(minimumInterval: 0.75, paused: reduceMotion)) { context in
            let active = reduceMotion ? 1 : Int(context.date.timeIntervalSinceReferenceDate / 0.75) % 3
            HStack(spacing: 6) {
                Text("見本").font(.caption).foregroundStyle(.secondary).padding(.trailing, 6)
                ForEach(0..<3) { index in
                    Text(["⇧ Shift", "A", "S"][index]).font(.headline)
                        .frame(width: index == 0 ? 78 : 42, height: 38)
                        .foregroundStyle(index == active ? BrandPalette.primaryButtonForeground : Color.primary)
                        .background(index == active ? BrandPalette.primaryButtonBackground : Color.primary.opacity(0.08),
                                    in: RoundedRectangle(cornerRadius: 10))
                }
            }
        }.accessibilityHidden(true)
        card {
            Text("入力監視 · " + (unknown ? "未確認" : "未許可")).font(.headline)
            Text("他のアプリで押したキーを表示するには、入力監視の許可が必要です。")
            Text(unknown ? "許可を求める画面でシステム設定を開き、KeyLens をオンにします。" :
                    "一覧に KeyLens があればオンにします。なければKeyLens カードを一覧にドラッグするか、「＋」から追加してください。")
            Text(controls.feedback.isEmpty ? "再起動を求められたら、KeyLens を開き直してください。" : controls.feedback)
                .font(.caption).foregroundStyle(.secondary)
        }
        .fixedSize(horizontal: false, vertical: true)
        Text("入力内容をディスクに保存したり、外部に送信したりしません。\n画面共有中は、押したキーが相手に見える場合があります。")
            .font(.caption).foregroundStyle(.secondary).multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
        button(.primary, unknown ? "入力監視の許可を求める" : "システム設定を開く", prominent: true)
        HStack(spacing: 26) {
            button(.refresh, "許可を再確認")
            button(.alternative, unknown ? "システム設定を開く" : "このアプリを Finder で表示")
        }
    }

    @ViewBuilder private var test: some View {
        Label("入力監視は許可済みです", systemImage: "checkmark.circle").foregroundStyle(.secondary)
        title(controls.received ? "Shift を検出しました" : "Shift を押し続けてください")
        card {
            Text(model.positionStore.hasStoredPosition ? "画面上のキーボードを確認してください。" : "画面下部のキーボードを確認してください。")
            Text("押している間に ⇧ Shift が光りますか？").font(.headline)
            Text("表示中の配列 · \(model.activeLayoutDisplayName)").foregroundStyle(.secondary)
        }
        if controls.received {
            button(.primary, "光りました", prominent: true)
        } else {
            Label(controls.restarted ? "監視を再開始しました。もう一度 Shift を押してください。" : "Shift の入力を待っています", systemImage: "keyboard")
                .frame(height: 40)
        }
        HStack(spacing: 28) {
            button(.help, "表示されません")
            button(.later, "確認をスキップ")
        }
    }

    @ViewBuilder private var recovery: some View {
        title(controls.received ? "Shift は届いています" : "まだ Shift が届いていません")
        if controls.received {
            if controls.needsCornix {
                Text("Cornix LP の接続を確認してください。")
                button(.reconnect, "Vial に再接続して試す", prominent: true)
            } else {
                Text("キーボードの位置を戻して、もう一度 Shift を押してください。")
            }
            button(.reset, "画面下部中央に戻して試す", prominent: !controls.needsCornix)
        } else {
            card {
                Text(controls.restarted ? "再開始しても届かない場合は、メニューの「状態と診断」を確認し、KeyLens を再起動してください。" :
                        "入力監視を再開始して、もう一度 Shift を押してください。")
            }
            button(.restart, "入力監視を再開始", prominent: true)
        }
        HStack(spacing: 28) {
            button(.retry, "確認に戻る")
            button(.later, "確認をスキップ")
        }
    }

    private func option<Value: Equatable>(_ action: GuideAction, _ label: String, _ choices: [Value],
                                          _ current: Value, title: KeyPath<Value, String>,
                                          select: @escaping (Value) -> Void) -> some View {
        HStack {
            Text(label).fontWeight(.medium).frame(width: 80, alignment: .leading)
            GuidePopup(controls: controls, action: action, label: label,
                       titles: choices.map { $0[keyPath: title] },
                       selected: choices.firstIndex(of: current)) { index in
                select(choices[index])
            }
            .frame(maxWidth: .infinity, minHeight: 28)
            .fixedSize(horizontal: false, vertical: true)
            .overlay(ring(action))
        }.padding(.vertical, 3)
    }

    @ViewBuilder private var options: some View {
        title("キーボードの表示を選ぶ")
        Text("変更はすぐに保存されます。")
            .font(.callout).foregroundStyle(.secondary)
        card {
            option(.layout, "配列", controls.layouts, model.layoutSelection, title: \.displayName) {
                model.layoutSelection = $0
            }
            Divider()
            option(.position, "表示位置", controls.positions, controls.position, title: \.rawValue,
                   select: controls.selectPosition)
            Divider()
            option(.theme, "テーマ", OverlayTheme.allCases, model.overlayTheme, title: \.rawValue) {
                model.overlayTheme = $0
            }
        }
        button(.primary, "次へ", prominent: true)
        button(.back, "Shift をもう一度試す")
    }

    @ViewBuilder private var menu: some View {
        Image(nsImage: BrandAssets.menuBarImage()).resizable().frame(width: 42, height: 42)
        title("次はメニューバーから")
        card {
            Text("画面上部のこのアイコンをクリックしてください。")
            Text("「設定…」で配列や表示位置を調整できます。")
            Text("「初回案内を開く…」で Shift の確認やテーマの変更ができます。")
        }
        button(.finish, "KeyLens を使い始める", prominent: true)
        button(.back, "表示の選択に戻る")
    }
}

private struct GuidePopup: NSViewRepresentable {
    let controls: GuideControls
    let action: GuideAction
    let label: String
    let titles: [String]
    let selected: Int?
    let select: (Int) -> Void

    @MainActor
    final class Coordinator: NSObject, NSMenuDelegate {
        var popup: GuidePopup
        init(_ popup: GuidePopup) { self.popup = popup }

        func menuWillOpen(_ menu: NSMenu) {
            popup.controls.trackingMenu = true
            popup.controls.focus = popup.action
        }

        func menuDidClose(_ menu: NSMenu) {
            popup.controls.trackingMenu = false
        }

        @objc func choose(_ sender: NSPopUpButton) {
            let index = sender.indexOfSelectedItem
            guard popup.titles.indices.contains(index), index != popup.selected else { return }
            popup.select(index)
        }
    }

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeNSView(context: Context) -> NSPopUpButton {
        let button = NSPopUpButton(frame: .zero, pullsDown: false)
        button.setAccessibilityLabel(label)
        button.target = context.coordinator
        button.action = #selector(Coordinator.choose(_:))
        button.menu?.delegate = context.coordinator
        button.setContentHuggingPriority(.defaultLow, for: .horizontal)
        controls.openMenu[action] = { [weak button] in button?.performClick(nil) }
        return button
    }

    func updateNSView(_ button: NSPopUpButton, context: Context) {
        guard !controls.trackingMenu else { return }
        context.coordinator.popup = self
        if button.itemTitles != titles {
            button.removeAllItems()
            button.addItems(withTitles: titles)
        }
        if let selected, button.indexOfSelectedItem != selected { button.selectItem(at: selected) }
    }
}

final class PermissionPanel: NSPanel {
    private(set) var controls: GuideControls?

    static func make(controls: GuideControls) -> PermissionPanel {
        let panel = PermissionPanel(contentRect: NSRect(origin: .zero, size: PermissionGuideView.size),
                                    styleMask: .borderless, backing: .buffered, defer: false)
        panel.title = "KeyLens の初回設定と表示確認"
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.isMovableByWindowBackground = true
        panel.level = .normal
        panel.hidesOnDeactivate = false
        controls.yieldToSystem = { [weak panel] in
            // Give up the front before the asynchronous system UI appears.
            // Keep the guide alive so its permission check and current step survive.
            panel?.orderBack(nil)
        }
        panel.isReleasedWhenClosed = false
        panel.collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary]
        let glass = NSVisualEffectView(frame: panel.contentLayoutRect)
        glass.material = .hudWindow
        glass.blendingMode = .behindWindow
        glass.state = .active
        glass.wantsLayer = true
        glass.layer?.cornerRadius = 28
        glass.layer?.cornerCurve = .continuous
        glass.layer?.masksToBounds = true
        panel.contentView = glass
        panel.controls = controls
        let guide = PermissionGuideView(controls: controls)
            .task {
                while !Task.isCancelled {
                    do { try await Task.sleep(for: .seconds(1)) } catch { return }
                    controls.model.checkGuidePermission()
                }
            }
        let host = NSHostingView(rootView: guide)
        host.frame = glass.bounds
        glass.addSubview(host)
        return panel
    }

    override func sendEvent(_ event: NSEvent) {
        if controls?.handle(event) == true { return }
        super.sendEvent(event)
    }

    override var canBecomeKey: Bool { true }

    override func becomeKey() {
        super.becomeKey()
        controls?.inputHelper.stop()
        controls?.model.checkGuidePermission()
    }
}

@MainActor
public final class PermissionGuideWindowController: NSWindowController {
    public static let shared = PermissionGuideWindowController()

    private init() { super.init(window: nil) }
    public required init?(coder: NSCoder) { nil }

    enum LaunchAction { case primary, settings }

    public func show(model: AppModel) {
        show(model: model, action: nil)
    }

    func show(model: AppModel, action: LaunchAction?) {
        model.checkGuidePermission()
        if window == nil {
            if !model.isPermissionGranted { model.defaults.set(true, forKey: GuideLaunch.pending) }
            let controls = GuideControls(model: model) { [weak self, weak model] in
                model?.defaults.set(false, forKey: GuideLaunch.pending)
                self?.close()
            }
            let panel = PermissionPanel.make(controls: controls)
            panel.center()
            // Leave room for the default keyboard below the guide.
            if !model.positionStore.hasStoredPosition, let bounds = panel.screen?.visibleFrame {
                panel.setFrameTopLeftPoint(CGPoint(x: panel.frame.minX, y: bounds.maxY - 12))
            }
            window = panel
        }
        guard let panel = window as? PermissionPanel, let controls = panel.controls else { return }
        // A menu or settings shortcut must not enqueue a competing app activation.
        switch action {
        case .settings:
            controls.showSettings()
            if controls.feedback.isEmpty { return }
        case .primary where model.inputMonitoringStatus == .unknown:
            controls.perform(.primary)
            return
        default: break
        }
        NSApp.activate(ignoringOtherApps: true)
        panel.makeKeyAndOrderFront(nil)
    }

    public override func close() {
        (window as? PermissionPanel)?.controls?.inputHelper.stop()
        window?.contentView = nil
        super.close()
        window = nil
    }
}
