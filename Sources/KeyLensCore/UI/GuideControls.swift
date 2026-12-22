import AppKit
import Combine

enum GuideLaunch {
    static let pending = "keylens.guide.pending"

    // Preserve the quiet launch of existing, already authorized installations.
    static func shouldPresent(defaults: UserDefaults, granted: Bool) -> Bool {
        defaults.object(forKey: pending) as? Bool ?? !granted
    }
}

enum OverlayTheme: String, CaseIterable {
    case system = "システムに合わせる"
    case light = "ライト"
    case dark = "ダーク"

    var appearance: NSAppearance? {
        switch self {
        case .system: nil
        case .light: NSAppearance(named: .aqua)
        case .dark: NSAppearance(named: .darkAqua)
        }
    }
}

extension AppModel {
    var overlayTheme: OverlayTheme {
        get { OverlayTheme(rawValue: defaults.string(forKey: "keylens.overlayTheme") ?? "") ?? .system }
        set {
            objectWillChange.send()
            defaults.set(newValue.rawValue, forKey: "keylens.overlayTheme")
            applyOverlayTheme()
        }
    }

    func applyOverlayTheme() {
        panelController?.panel.appearance = overlayTheme.appearance
    }

    func placeOverlayAtTop() {
        guard let panelController, let screen = NSScreen.main else { return }
        let panel = panelController.panel
        let bounds = screen.visibleFrame
        let origin = CGPoint(x: bounds.midX - panel.frame.width / 2,
                             y: bounds.maxY - panel.frame.height - PanelPositionStore.bottomMargin)
        panel.setFrameOrigin(positionStore.clamp(origin: origin, contentSize: panel.frame.size, to: bounds))
        panelController.persistCurrentPosition(using: positionStore)
    }
}

enum GuideAction: Hashable {
    case primary, refresh, alternative, close, later, help, restart, reset, reconnect, retry
    case layout, position, theme, finish, back
}

@MainActor
final class GuideControls: ObservableObject {
    enum Step { case permission, test, recovery, options, menu }
    @Published var focus: GuideAction?
    @Published var feedback = ""
    @Published private(set) var step: Step
    @Published private(set) var received = false
    @Published private(set) var restarted = false
    enum Position: String { case saved = "保存した位置", bottom = "画面下部", top = "画面上部" }
    @Published private(set) var position: Position
    let model: AppModel
    private let onClose: () -> Void
    private var subscriptions = Set<AnyCancellable>()

    init(model: AppModel, onClose: @escaping () -> Void) {
        self.model = model
        self.onClose = onClose
        step = model.isPermissionGranted ? .test : .permission
        position = model.positionStore.hasStoredPosition ? .saved : .bottom
        model.$inputMonitoringStatus.dropFirst().sink { [weak self] status in
            self?.received = false
            self?.restarted = false
            self?.move(to: status.isGranted ? .test : .permission)
        }.store(in: &subscriptions)
        model.privateInputCleared.sink { [weak self] in
            guard let self else { return }
            received = false
            restarted = false
            if step == .test || step == .recovery { move(to: .test) }
        }.store(in: &subscriptions)
        model.guideShiftPressed.sink { [weak self] in
            guard let self, !self.model.isInputSuppressed, step == .test || step == .recovery else { return }
            received = true
            feedback = ""
            if step == .recovery { move(to: .test) }
        }.store(in: &subscriptions)
    }

    private func move(to next: Step) {
        step = next
        focus = nil
        feedback = ""
    }

    let inputHelper = InputMonitoringHelper()
    var yieldToSystem: () -> Void = {}
    var openSettings: @MainActor () -> Bool = SystemSettingsLauncher.openInputMonitoringSettings
    var revealApp: () -> Void = {
        NSWorkspace.shared.activateFileViewerSelecting([Bundle.main.bundleURL])
    }

    func showSettings() {
        yieldToSystem()
        if openSettings() {
            feedback = ""
            inputHelper.begin(model: model)
        } else {
            inputHelper.stop()
            feedback = "システム設定 → プライバシーとセキュリティ → 入力監視を開いてください。"
        }
    }

    var needsCornix: Bool {
        model.activeLayoutID == .cornixLP42 && model.vialRawHIDEnabled && !model.rawHIDConnected
    }

    var actions: [GuideAction] {
        if model.isInputSuppressed && (step == .test || step == .recovery) {
            return [.later, .close]
        }
        return switch step {
        case .permission: [.primary, .refresh, .alternative, .close]
        case .test: (received ? [.primary] : []) + [.help, .later, .close]
        case .recovery: (received ? (needsCornix ? [.reconnect, .reset] : [.reset]) : [.restart]) + [.retry, .later, .close]
        case .options: [.layout, .position, .theme, .primary, .back, .close]
        case .menu: [.finish, .back, .close]
        }
    }

    private func retry() {
        received = false
        move(to: model.isPermissionGranted ? .test : .permission)
    }

    func perform(_ action: GuideAction) {
        model.refreshPrivacy()
        guard actions.contains(action) else { return }
        switch action {
        case .close, .finish: onClose()
        case .primary:
            switch step {
            case .permission:
                if model.inputMonitoringStatus == .unknown {
                    yieldToSystem()
                    model.requestInputMonitoringPermission()
                    inputHelper.begin(model: model)
                    if model.inputMonitoringStatus == .unknown {
                        feedback = "確認画面が出ない場合は「システム設定を開く」を押してください。"
                    }
                } else { showSettings() }
            case .test: move(to: .options)
            case .options: move(to: .menu)
            default: break
            }
        case .refresh:
            model.restartInputMonitoring()
            if !model.isPermissionGranted {
                feedback = "オンでも未許可なら、一覧から削除し、このアプリを追加して開き直してください。"
            }
        case .alternative:
            if model.inputMonitoringStatus == .unknown { showSettings() }
            else { revealApp() }
        case .later: move(to: .options)
        case .help:
            model.checkGuidePermission()
            if model.isPermissionGranted { move(to: .recovery) }
        case .restart:
            model.restartInputMonitoring()
            restarted = model.isPermissionGranted
            retry()
        case .reset:
            model.resetPositionToDefault()
            position = .bottom
            retry()
        case .reconnect:
            model.retryRawHIDConnection()
            retry()
        case .retry: retry()
        case .back:
            if step == .menu { move(to: .options) } else { retry() }
        case .layout, .position, .theme:
            openMenu[action]?()
        }
    }

    var openMenu: [GuideAction: () -> Void] = [:]
    var trackingMenu = false

    var layouts: [LayoutSelection] {
        LayoutSelection.allCases.filter { $0 != .custom || model.customLayoutName != nil }
    }

    var positions: [Position] {
        position == .saved ? [.saved, .bottom, .top] : [.bottom, .top]
    }

    func selectPosition(_ choice: Position) {
        guard choice != position, choice != .saved else { return }
        if choice == .top { model.placeOverlayAtTop() }
        else { model.resetPositionToDefault() }
        position = choice
    }

    private func next<T: Equatable>(_ current: T?, in choices: [T], backwards: Bool = false) -> T {
        guard let current, let index = choices.firstIndex(of: current) else {
            return choices[backwards ? choices.count - 1 : 0]
        }
        return choices[(index + (backwards ? choices.count - 1 : 1)) % choices.count]
    }

    // Plain buttons must also work when macOS keyboard navigation is disabled.
    func handle(_ event: NSEvent) -> Bool {
        guard !trackingMenu, event.type == .keyDown,
              event.modifierFlags.intersection([.command, .control, .option]).isEmpty else { return false }
        switch event.keyCode {
        case 48, 123...126:
            if (event.keyCode == 125 || event.keyCode == 126), let focus, let open = openMenu[focus], step == .options {
                if !event.isARepeat { open() }
                return true
            }
            let backwards = event.keyCode == 123 || event.keyCode == 126 || event.modifierFlags.contains(.shift)
            focus = next(focus, in: actions, backwards: backwards)
        case 36, 49, 76:
            if !event.isARepeat { perform(focus ?? (step == .menu ? .finish : .primary)) }
        case 53: perform(.close)
        default: return false
        }
        return true
    }
}
