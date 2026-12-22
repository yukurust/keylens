import AppKit
import SwiftUI

enum GuideAction: Hashable {
    case primary, refresh, alternative, close

    static func actions(granted: Bool) -> [Self] {
        granted ? [.primary, .refresh, .close] : [.primary, .refresh, .alternative, .close]
    }

    static func next(after current: Self?, backwards: Bool, granted: Bool) -> Self {
        let choices = actions(granted: granted)
        guard let current, let index = choices.firstIndex(of: current) else {
            return backwards ? .close : .primary
        }
        return choices[(index + (backwards ? choices.count - 1 : 1)) % choices.count]
    }
}

@MainActor
final class GuideControls: ObservableObject {
    @Published var focus: GuideAction?
    @Published var feedback = ""
    let model: AppModel
    let onClose: () -> Void

    init(model: AppModel, onClose: @escaping () -> Void) {
        self.model = model
        self.onClose = onClose
    }

    var openSettings: @MainActor () -> Bool = SystemSettingsLauncher.openInputMonitoringSettings
    var revealApp: () -> Void = {
        NSWorkspace.shared.activateFileViewerSelecting([Bundle.main.bundleURL])
    }

    func showSettings() {
        feedback = openSettings() ? "" : "システム設定 → プライバシーとセキュリティ → 入力監視を開いてください。"
    }

    func perform(_ action: GuideAction) {
        switch action {
        case .close: onClose()
        case .primary:
            switch model.inputMonitoringStatus {
            case .granted: onClose()
            case .unknown:
                model.requestInputMonitoringPermission()
                if model.inputMonitoringStatus == .unknown {
                    feedback = "確認画面が出ない場合は、下の「システム設定を開く」を押してください。"
                }
            case .denied: showSettings()
            }
        case .refresh:
            model.restartInputMonitoring()
            feedback = model.isPermissionGranted
                ? "入力監視を再開始しました。Shift キーで確認してください。"
                : "オンでも未許可なら、一覧から削除し、このアプリを追加して開き直してください。"
        case .alternative:
            if model.inputMonitoringStatus == .unknown { showSettings() }
            else { revealApp() }
        }
    }

    // Plain buttons must also work when macOS keyboard navigation is disabled.
    func handle(_ event: NSEvent) -> Bool {
        guard event.type == .keyDown,
              event.modifierFlags.intersection([.command, .control, .option]).isEmpty else { return false }
        switch event.keyCode {
        case 48, 123...126:
            let backwards = event.keyCode == 123 || event.keyCode == 126 || event.modifierFlags.contains(.shift)
            focus = GuideAction.next(after: focus, backwards: backwards, granted: model.isPermissionGranted)
        case 36, 49, 76:
            if !event.isARepeat { perform(focus ?? .primary) }
        case 53: onClose()
        default: return false
        }
        return true
    }
}

public struct PermissionGuideView: View {
    static let size = CGSize(width: 500, height: 510)
    @ObservedObject private var model: AppModel
    @ObservedObject private var controls: GuideControls
    private var unknown: Bool { model.inputMonitoringStatus == .unknown }
    private var ready: Bool { model.isPermissionGranted }

    public init(model: AppModel, onClose: @escaping () -> Void) {
        self.init(controls: GuideControls(model: model, onClose: onClose))
    }

    init(controls: GuideControls) {
        self.controls = controls
        self.model = controls.model
    }

    public var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 18) {
                keycap("⌘", angle: -14)
                BrandMark(size: 94).shadow(color: .black.opacity(0.16), radius: 8, y: 5)
                keycap(ready ? "✓" : "↵", angle: 14)
            }
            .accessibilityHidden(true)
            Text(ready ? (model.hasReceivedKeyboardInput ? "入力を確認しました" : "入力監視は許可済みです") : "KeyLens へようこそ")
                .font(.system(size: 26, weight: .bold, design: .rounded))
                .padding(.top, 10)
            Text(ready ? "Shift キーを押して、画面のキーボードが光るか確認してください。" : "押したキーが、画面上のキーボードで光ります。")
                .font(.system(size: 14)).foregroundStyle(.secondary).padding(.top, 6)
            permissionCard.padding(.vertical, 20)
            Button { controls.perform(.primary) } label: {
                HStack {
                    Text(ready ? "KeyLens を使い始める" : unknown ? "入力監視の許可を求める" : "システム設定を開く")
                    Image(systemName: ready ? "arrow.right" : "arrow.up.right")
                }
                .font(.system(size: 14, weight: .semibold))
                .frame(maxWidth: .infinity, minHeight: 42)
                .foregroundStyle(BrandPalette.primaryButtonForeground)
                .background(BrandPalette.primaryButtonBackground, in: Capsule())
                .contentShape(Capsule())
            }
            .overlay(ring(.primary))
            HStack(spacing: 24) {
                Button(ready ? "入力監視を再開始" : "許可を再確認") { controls.perform(.refresh) }
                .overlay(ring(.refresh))
                if !ready {
                    Button(unknown ? "システム設定を開く" : "このアプリを Finder で表示") { controls.perform(.alternative) }
                        .overlay(ring(.alternative))
                }
            }
            .font(.system(size: 13, weight: .medium)).padding(.top, 14)
            Label("入力内容をディスクに保存したり、外部に送信したりしません。", systemImage: "lock")
                .font(.system(size: 12)).foregroundStyle(.secondary).padding(.top, 20)
        }
        .padding(.horizontal, 34)
        .frame(width: Self.size.width, height: Self.size.height)
        .overlay(alignment: .topTrailing) {
            Button(action: controls.onClose) {
                Image(systemName: "xmark").font(.system(size: 12, weight: .semibold))
                    .frame(width: 28, height: 28).background(.primary.opacity(0.07), in: Circle())
            }
            .accessibilityLabel("閉じる")
            .overlay(ring(.close))
            .keyboardShortcut(.cancelAction)
            .padding(16)
        }
        .buttonStyle(.plain)
        .background(alignment: .top) {
            BrandPalette.rainbowGradient.opacity(0.16)
                .mask(LinearGradient(colors: [.white, .clear], startPoint: .top, endPoint: .bottom))
                .frame(height: 176)
        }
        .background {
            BrandPalette.windowBackground.opacity(0.82)
                .gesture(WindowDragGesture())
        }
        .clipShape(RoundedRectangle(cornerRadius: 28, style: .continuous))
        .onChange(of: model.inputMonitoringStatus) {
            controls.feedback = ""
            if controls.focus != nil { controls.focus = .primary }
        }
    }

    private func ring(_ action: GuideAction) -> some View {
        Capsule().stroke(Color.accentColor, lineWidth: 3)
            .padding(-5).opacity(controls.focus == action ? 1 : 0)
            .allowsHitTesting(false)
    }

    private var permissionCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Label("入力監視", systemImage: "keyboard").font(.headline)
                Spacer()
                Label(ready ? "許可済み" : model.inputMonitoringStatus == .unknown ? "未確認" : "未許可",
                      systemImage: ready ? "checkmark.circle.fill" : "circle.dashed")
                    .font(.system(size: 12, weight: .medium))
            }
            if ready {
                BrandGradientRule()
                Text("打鍵に合わせてキーボードが表示されます。")
                Text("反応しない場合は、入力監視を再開始するか、KeyLens を再起動してください。")
            } else {
                Text("他のアプリで押したキーも表示するために必要です。")
                Label(unknown ? "下のボタンで許可を求め、システム設定を開きます。" : "システム設定の「入力監視」で KeyLens をオンにします。", systemImage: "1.circle.fill")
                Label("再起動を求められたら、KeyLens を開き直します。", systemImage: "2.circle")
            }
            Text(controls.feedback.isEmpty ? (ready ? "設定はメニューバーの KeyLens から変更できます。" : "一覧にない場合は「＋」で起動中の KeyLens.app を追加してください。") : controls.feedback)
                .font(.system(size: 11)).foregroundStyle(.secondary)
        }
        .font(.system(size: 13))
        .padding(.horizontal, 18)
        .frame(maxWidth: .infinity, minHeight: 158, alignment: .leading)
        .background(.primary.opacity(0.045), in: RoundedRectangle(cornerRadius: 18))
        .overlay(RoundedRectangle(cornerRadius: 18).stroke(.primary.opacity(0.09)))
    }

    private func keycap(_ glyph: String, angle: Double) -> some View {
        Text(glyph).font(.system(size: 22, weight: .medium)).foregroundStyle(.secondary)
            .frame(width: 44, height: 44)
            .background(.background.opacity(0.75), in: RoundedRectangle(cornerRadius: 11))
            .overlay(RoundedRectangle(cornerRadius: 11).stroke(.primary.opacity(0.12)))
            .shadow(color: .black.opacity(0.10), radius: 2, y: 3)
            .rotationEffect(.degrees(angle))
    }
}

final class PermissionPanel: NSPanel {
    fileprivate var controls: GuideControls?

    static func make(controls: GuideControls) -> PermissionPanel {
        let panel = PermissionPanel(contentRect: NSRect(origin: .zero, size: PermissionGuideView.size),
                                    styleMask: .borderless, backing: .buffered, defer: false)
        panel.title = "KeyLens の権限"
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.isMovableByWindowBackground = true
        panel.hidesOnDeactivate = false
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
        level = .floating
    }

    // Keep the System Settings switches accessible even on a small display.
    override func resignKey() {
        super.resignKey()
        level = .normal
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
            let controls = GuideControls(model: model) { [weak self] in self?.close() }
            let panel = PermissionPanel.make(controls: controls)
            panel.center()
            window = panel
        }
        NSApp.activate(ignoringOtherApps: true)
        window?.makeKeyAndOrderFront(nil)
        guard let controls = (window as? PermissionPanel)?.controls else { return }
        switch action {
        case .settings: controls.showSettings()
        case .primary: if model.inputMonitoringStatus == .unknown { controls.perform(.primary) }
        case nil: break
        }
    }

    public override func close() {
        window?.contentView = nil
        super.close()
        window = nil
    }
}
