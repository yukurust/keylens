import AppKit

/// The drag advertises a file URL, never the icon bitmap or a movable file.
@MainActor
final class ApplicationDragIcon: NSImageView, NSDraggingSource {
    let url: URL
    static let operations: NSDragOperation = [.copy, .link]

    init(url: URL, frame: CGRect) {
        self.url = url
        super.init(frame: frame)
        image = NSWorkspace.shared.icon(forFile: url.path)
        imageScaling = .scaleProportionallyUpOrDown
        toolTip = "KeyLens.app を入力監視の一覧にドラッグ"
        setAccessibilityLabel(toolTip)
    }

    required init?(coder: NSCoder) { nil }
    override var mouseDownCanMoveWindow: Bool { false }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func resetCursorRects() { addCursorRect(bounds, cursor: .openHand) }

    func draggingItem() -> NSDraggingItem {
        let item = NSDraggingItem(pasteboardWriter: url as NSURL)
        item.setDraggingFrame(bounds, contents: image)
        return item
    }

    override func mouseDown(with event: NSEvent) {
        beginDraggingSession(with: [draggingItem()], event: event, source: self)
    }

    func draggingSession(_ session: NSDraggingSession, sourceOperationMaskFor context: NSDraggingContext) -> NSDragOperation {
        Self.operations
    }

    func ignoreModifierKeys(for session: NSDraggingSession) -> Bool { true }
}

final class InputMonitoringPanel: NSPanel {
    static let size = CGSize(width: 216, height: 168)
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
    var dismiss: (() -> Void)?
    let appURL: URL

    init(appURL: URL) {
        self.appURL = appURL
        super.init(contentRect: CGRect(origin: .zero, size: Self.size),
                   styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        title = "KeyLens を入力監視に追加"
        isOpaque = false
        backgroundColor = .clear
        hasShadow = true
        level = .floating
        hidesOnDeactivate = false
        isMovableByWindowBackground = true
        isReleasedWhenClosed = false
        collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary, .transient]
        let glass = NSVisualEffectView(frame: contentLayoutRect)
        glass.material = .hudWindow
        glass.state = .active
        glass.blendingMode = .behindWindow
        glass.wantsLayer = true
        glass.layer?.cornerRadius = 22
        glass.layer?.cornerCurve = .continuous
        glass.layer?.masksToBounds = true
        glass.layer?.borderWidth = 1
        glass.layer?.borderColor = NSColor.white.withAlphaComponent(0.18).cgColor
        contentView = glass

        let grip = CALayer()
        grip.frame = CGRect(x: 91, y: 159, width: 34, height: 4)
        grip.backgroundColor = NSColor.white.withAlphaComponent(0.35).cgColor
        grip.cornerRadius = 2
        glass.layer?.addSublayer(grip)
        glass.addSubview(ApplicationDragIcon(url: appURL, frame: CGRect(x: 10, y: 96, width: 64, height: 64)))
        func label(_ text: String, _ frame: CGRect, _ font: NSFont, secondary: Bool = false) {
            let field = NSTextField(labelWithString: text)
            field.frame = frame
            field.font = font
            field.textColor = secondary ? .secondaryLabelColor : .labelColor
            glass.addSubview(field)
        }
        label("KeyLens", CGRect(x: 80, y: 128, width: 100, height: 23), .systemFont(ofSize: 18, weight: .semibold))
        label("入力監視", CGRect(x: 80, y: 108, width: 100, height: 18), .systemFont(ofSize: 12), secondary: true)
        label("アイコンを一覧にドラッグ", CGRect(x: 14, y: 74, width: 190, height: 20), .systemFont(ofSize: 14, weight: .semibold))
        label("登録済みならスイッチをオンに", CGRect(x: 14, y: 53, width: 190, height: 18), .systemFont(ofSize: 12))
        label("追加できない場合は「＋」を使用", CGRect(x: 14, y: 34, width: 190, height: 18), .systemFont(ofSize: 12))
        let finder = NSButton(title: "Finder で表示", target: self, action: #selector(reveal))
        finder.bezelStyle = .rounded
        finder.controlSize = .small
        finder.frame = CGRect(x: 12, y: 8, width: 106, height: 23)
        glass.addSubview(finder)
        let close = NSButton(image: NSImage(systemSymbolName: "xmark.circle.fill", accessibilityDescription: "閉じる")!,
                             target: self, action: #selector(hideHelper))
        close.isBordered = false
        close.contentTintColor = .secondaryLabelColor
        close.frame = CGRect(x: 182, y: 136, width: 26, height: 26)
        glass.addSubview(close)
    }

    @objc private func hideHelper() { dismiss?() }
    @objc private func reveal() {
        dismiss?()
        NSWorkspace.shared.activateFileViewerSelecting([appURL])
    }

    static func placement(settings: CGRect, screens: [CGRect]) -> CGRect? {
        func area(_ rect: CGRect) -> CGFloat { rect.isNull ? 0 : rect.width * rect.height }
        guard let screen = screens.max(by: { area($0.intersection(settings)) < area($1.intersection(settings)) }),
              screen.intersects(settings) else { return nil }
        let bounds = screen.insetBy(dx: 8, dy: 8)
        let w = size.width, h = size.height
        guard bounds.width >= w, bounds.height >= h else { return nil }
        let y = min(max(settings.maxY - h - 90, bounds.minY), bounds.maxY - h)
        let x = min(max(settings.minX + 8, bounds.minX), bounds.maxX - w)
        let candidates = [
            CGPoint(x: settings.minX - w - 12, y: y),
            CGPoint(x: settings.maxX + 12, y: y),
            CGPoint(x: x, y: settings.maxY + 12),
            CGPoint(x: x, y: settings.minY - h - 12),
            CGPoint(x: x, y: y) // No exterior space: stay over the sidebar.
        ]
        return candidates.map { CGRect(origin: $0, size: size) }.first(where: bounds.contains)
    }
}

/// Armed only by an explicit onboarding action. No AX access or screen capture.
@MainActor
final class InputMonitoringHelper {
    private(set) var panel: InputMonitoringPanel?
    private var observation: Task<Void, Never>?
    private var deadline = ContinuousClock.now
    private var previousTarget: CGRect?
    private var previousScreens: [CGRect] = []

    func begin(model: AppModel, url: URL = Bundle.main.bundleURL) {
        stop()
        guard !model.isPermissionGranted, url.isFileURL, url.pathExtension == "app" else { return }
        let helper = InputMonitoringPanel(appURL: url)
        helper.dismiss = { [weak self] in self?.stop() }
        panel = helper
        deadline = .now + .seconds(90)
        observation = Task { @MainActor [weak self, weak model] in
            while !Task.isCancelled {
                guard let model, self != nil else { return }
                self?.update(model: model)
                do { try await Task.sleep(for: .milliseconds(200)) } catch { return }
            }
        }
    }

    func stop() {
        observation?.cancel()
        observation = nil
        panel?.orderOut(nil)
        panel = nil
        previousTarget = nil
    }

    private func update(model: AppModel) {
        guard let panel, !model.isPermissionGranted else { stop(); return }
        guard let app = NSWorkspace.shared.frontmostApplication,
              app.bundleIdentifier == "com.apple.systempreferences" else {
            if previousTarget != nil || ContinuousClock.now >= deadline { stop() }
            return
        }
        guard let top = Self.settingsWindow(pid: app.processIdentifier) else {
            panel.orderOut(nil)
            if ContinuousClock.now >= deadline { stop() }
            return
        }
        let screens = NSScreen.screens.map(\.visibleFrame)
        guard let frame = InputMonitoringPanel.placement(settings: top, screens: screens) else {
            panel.orderOut(nil)
            return
        }
        // Preserve manual placement until the target moves or displays change.
        let offscreen = NSEvent.pressedMouseButtons == 0 && !screens.contains { $0.contains(panel.frame) }
        if previousTarget != top || previousScreens != screens || offscreen {
            panel.setFrame(frame, display: false)
            previousTarget = top
            previousScreens = screens
        }
        if !panel.isVisible { panel.orderFrontRegardless() }
    }

    private static func settingsWindow(pid: pid_t) -> CGRect? {
        guard let height = NSScreen.screens.first?.frame.maxY,
              let windows = CGWindowListCopyWindowInfo(.optionOnScreenOnly, 0) as? [[String: Any]] else { return nil }
        for window in windows where window[kCGWindowOwnerPID as String] as? pid_t == pid
            && window[kCGWindowLayer as String] as? Int == 0 {
            guard let bounds = window[kCGWindowBounds as String] as? NSDictionary,
                  let frame = CGRect(dictionaryRepresentation: bounds) else { continue }
            // A small foreground sheet/dialog must not get a floating companion.
            guard frame.width >= 600, frame.height >= 400 else { return nil }
            return CGRect(x: frame.minX, y: height - frame.maxY, width: frame.width, height: frame.height)
        }
        return nil
    }
}
