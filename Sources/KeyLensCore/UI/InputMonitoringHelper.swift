import AppKit
import ApplicationServices

/// Only the file URL leaves the application. The drag image is a snapshot
/// of the entire card, independent of the placeholder left in the panel.
final class ApplicationDragCard: NSView, NSDraggingSource {
    let url: URL
    static let operations: NSDragOperation = [.copy, .link]
    private let icon: NSImage
    var ghost = false { didSet { if oldValue != ghost { needsDisplay = true } } }
    var onDrag: ((CGPoint?) -> Void)?

    init(url: URL, frame: CGRect) {
        self.url = url
        icon = NSWorkspace.shared.icon(forFile: url.path)
        super.init(frame: frame)
        toolTip = "KeyLens.app を入力監視の一覧にドラッグ"
        setAccessibilityElement(true)
        setAccessibilityRole(.image)
        setAccessibilityLabel(toolTip)
    }

    required init?(coder: NSCoder) { nil }
    override var mouseDownCanMoveWindow: Bool { false }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func resetCursorRects() { addCursorRect(bounds, cursor: .openHand) }

    override func draw(_ dirtyRect: NSRect) {
        let capsule = NSBezierPath(roundedRect: bounds.insetBy(dx: 1, dy: 1), xRadius: 15, yRadius: 15)
        NSColor.controlBackgroundColor.withAlphaComponent(ghost ? 0.25 : 0.98).setFill()
        capsule.fill()
        if ghost { capsule.setLineDash([4, 3], count: 2, phase: 0) }
        NSColor.labelColor.withAlphaComponent(ghost ? 0.35 : 0.22).setStroke()
        capsule.stroke()
        icon.draw(in: CGRect(x: 9, y: 7, width: 36, height: 36), from: .zero, operation: .sourceOver, fraction: ghost ? 0.24 : 1)
        let ink = NSColor.labelColor.withAlphaComponent(ghost ? 0.3 : 1)
        ("KeyLens" as NSString).draw(at: CGPoint(x: 51, y: 16), withAttributes: [
            .font: NSFont.systemFont(ofSize: 14, weight: .semibold), .foregroundColor: ink
        ])
        NSColor.labelColor.withAlphaComponent(ghost ? 0.15 : 0.4).setFill()
        for x in [126, 132] {
            for y in [18, 24, 30] {
                NSBezierPath(ovalIn: CGRect(x: CGFloat(x), y: CGFloat(y), width: 2.5, height: 2.5)).fill()
            }
        }
    }

    func draggingItem() -> NSDraggingItem {
        let item = NSDraggingItem(pasteboardWriter: url as NSURL)
        let image = NSImage(size: bounds.size)
        if let pixels = bitmapImageRepForCachingDisplay(in: bounds) {
            cacheDisplay(in: bounds, to: pixels)
            image.addRepresentation(pixels)
        }
        item.setDraggingFrame(bounds, contents: image)
        return item
    }

    override func mouseDown(with event: NSEvent) {
        let session = beginDraggingSession(with: [draggingItem()], event: event, source: self)
        session.animatesToStartingPositionsOnCancelOrFail = true
    }

    func draggingSession(_ session: NSDraggingSession, willBeginAt point: NSPoint) {
        onDrag?(NSEvent.mouseLocation)
    }
    func draggingSession(_ session: NSDraggingSession, movedTo point: NSPoint) {
        onDrag?(NSEvent.mouseLocation)
    }
    func draggingSession(_ session: NSDraggingSession, endedAt point: NSPoint, operation: NSDragOperation) {
        onDrag?(nil)
    }
    func draggingSession(_ session: NSDraggingSession, sourceOperationMaskFor context: NSDraggingContext) -> NSDragOperation {
        Self.operations
    }
    func ignoreModifierKeys(for session: NSDraggingSession) -> Bool { true }
}

final class DropHintView: NSView {
    var inside = false { didSet { if oldValue != inside { needsDisplay = true } } }
    override func draw(_ dirtyRect: NSRect) {
        let color = NSColor.controlAccentColor
        let frame = NSBezierPath(roundedRect: bounds.insetBy(dx: 1, dy: 1), xRadius: 12, yRadius: 12)
        // A native drop outline is not guaranteed. Keep an inset dashed cue
        // inside the list, leaving its outer edge free for any system border.
        color.withAlphaComponent(inside ? 0.045 : 0.11).setFill()
        frame.fill()
        let outline = inside ? NSBezierPath(roundedRect: bounds.insetBy(dx: 5, dy: 5), xRadius: 8, yRadius: 8) : frame
        if inside { outline.setLineDash([5, 4], count: 2, phase: 0) }
        color.setStroke()
        outline.lineWidth = inside ? 1.5 : 2
        outline.stroke()
        let badge = CGRect(x: bounds.midX - 55, y: bounds.midY - 13, width: 110, height: 26)
        color.setFill()
        NSBezierPath(roundedRect: badge, xRadius: 13, yRadius: 13).fill()
        let text = "ここにドロップ" as NSString
        let rgb = color.usingColorSpace(.sRGB) ?? .systemBlue
        let luminance = 0.213 * rgb.redComponent + 0.715 * rgb.greenComponent + 0.072 * rgb.blueComponent
        let attributes: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: 12, weight: .semibold),
            .foregroundColor: luminance > 0.56 ? NSColor.black : NSColor.white
        ]
        let size = text.size(withAttributes: attributes)
        text.draw(at: CGPoint(x: badge.midX - size.width / 2, y: badge.midY - size.height / 2), withAttributes: attributes)
    }
}

final class InputMonitoringPanel: NSPanel {
    static let size = CGSize(width: 250, height: 132)
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
    var dismiss: (() -> Void)?
    var didEndDrag: (() -> Void)?
    let card: ApplicationDragCard
    let instruction = NSTextField(labelWithString: "")
    private(set) var target: CGRect?
    private let hint = DropHintView()
    private(set) var highlight: NSPanel?
    private var dragPoint: CGPoint?

    init(appURL: URL) {
        card = ApplicationDragCard(url: appURL, frame: CGRect(x: 51, y: 82, width: 148, height: 50))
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
        let root = NSView(frame: contentLayoutRect)
        contentView = root
        let glass = NSVisualEffectView(frame: CGRect(x: 0, y: 0, width: Self.size.width, height: 106))
        glass.material = .hudWindow
        glass.state = .active
        glass.blendingMode = .behindWindow
        glass.wantsLayer = true
        glass.layer?.cornerRadius = 21
        glass.layer?.cornerCurve = .continuous
        glass.layer?.masksToBounds = true
        glass.layer?.backgroundColor = NSColor.black.withAlphaComponent(0.16).cgColor
        glass.layer?.borderWidth = 1
        glass.layer?.borderColor = NSColor.white.withAlphaComponent(0.19).cgColor
        root.addSubview(glass)
        root.addSubview(card)
        card.onDrag = { [weak self] in self?.updateDrag($0) }

        instruction.frame = CGRect(x: 6, y: 54, width: 238, height: 21)
        instruction.font = .systemFont(ofSize: 15, weight: .semibold)
        instruction.alignment = .center
        glass.addSubview(instruction)
        let alternative = NSTextField(labelWithString: "登録済みならオンに。追加できなければ「＋」")
        alternative.frame = CGRect(x: 4, y: 34, width: 242, height: 17)
        alternative.font = .systemFont(ofSize: 11)
        alternative.alignment = .center
        alternative.textColor = .secondaryLabelColor
        glass.addSubview(alternative)
        let finder = NSButton(title: "Finder で表示", target: self, action: #selector(reveal))
        finder.bezelStyle = .inline
        finder.frame = CGRect(x: 67, y: 7, width: 116, height: 23)
        glass.addSubview(finder)
        let close = NSButton(image: NSImage(systemSymbolName: "xmark.circle.fill", accessibilityDescription: "閉じる")!,
                             target: self, action: #selector(hideHelper))
        close.isBordered = false
        close.contentTintColor = .secondaryLabelColor
        close.frame = CGRect(x: 216, y: 73, width: 26, height: 26)
        glass.addSubview(close)
        updateDrag(nil)
    }

    @objc private func hideHelper() { dismiss?() }
    @objc private func reveal() {
        dismiss?()
        NSWorkspace.shared.activateFileViewerSelecting([card.url])
    }

    func follow(_ rect: CGRect?) {
        target = rect
        updateDrag(dragPoint)
    }

    func updateDrag(_ point: CGPoint?) {
        let ended = dragPoint != nil && point == nil
        dragPoint = point
        card.ghost = point != nil
        let above = target.map { frame.maxY <= $0.minY && frame.midX >= $0.minX && frame.midX <= $0.maxX } ?? false
        let dragging = target == nil ? "入力監視の一覧内でドロップ" : "一覧の中でドロップ"
        let text = point != nil ? dragging : (above ? "上の一覧にドラッグ" : "入力監視の一覧にドラッグ")
        instruction.textColor = point != nil ? .controlAccentColor : .labelColor
        if instruction.stringValue != text { instruction.stringValue = text }
        defer { if ended { didEndDrag?() } }
        guard let target, let point else {
            highlight?.orderOut(nil)
            highlight = nil
            return
        }
        hint.inside = target.contains(point)
        if highlight == nil {
            let window = NSPanel(contentRect: target, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
            window.isOpaque = false
            window.backgroundColor = .clear
            window.hasShadow = false
            window.ignoresMouseEvents = true
            window.level = .floating
            window.hidesOnDeactivate = false
            window.collectionBehavior = collectionBehavior
            hint.frame = CGRect(origin: .zero, size: target.size)
            window.contentView = hint
            window.orderFrontRegardless()
            highlight = window
        }
        if highlight?.frame != target { highlight?.setFrame(target, display: true) }
    }

    static func placement(settings: CGRect, screens: [CGRect], list: CGRect? = nil) -> CGRect? {
        func area(_ rect: CGRect) -> CGFloat { rect.isNull ? 0 : rect.width * rect.height }
        guard let screen = screens.max(by: { area($0.intersection(settings)) < area($1.intersection(settings)) }),
              screen.intersects(settings) else { return nil }
        let bounds = screen.insetBy(dx: 8, dy: 8)
        let w = size.width, h = size.height
        guard bounds.width >= w, bounds.height >= h else { return nil }
        let x = min(max((list?.midX ?? settings.midX + 116) - w / 2, bounds.minX), bounds.maxX - w)
        // Reserve the native add/remove strip. Never cover an identified list.
        // The measured 740 pt Settings pane ends its three-row list 244 pt
        // from the top. Allow for controls and two more rows. This estimate
        // only positions the movable card and must never define a drop target.
        let fallbackTop = max(settings.minY + 20 + h, settings.maxY - (244 + 36 + 2 * 42))
        let y = list.map { $0.minY - 36 - h } ?? (fallbackTop - h)
        let desired = CGRect(x: x, y: y, width: w, height: h)
        if bounds.contains(desired) { return desired }
        // Never position a detached card on a neighbouring display.
        if let list, !bounds.intersects(list) { return nil }
        let above = CGRect(x: x, y: settings.maxY + 8, width: w, height: h)
        if bounds.contains(above) { return above }
        let sideY = min(max(settings.midY - h / 2, bounds.minY), bounds.maxY - h)
        for sideX in [settings.minX - w - 10, settings.maxX + 10] {
            let side = CGRect(x: sideX, y: sideY, width: w, height: h)
            if bounds.contains(side) { return side }
        }
        return CGRect(x: bounds.minX, y: bounds.minY, width: w, height: h)
    }
}

/// Armed only by an explicit onboarding action. No permission prompts or screen capture.
@MainActor
final class InputMonitoringHelper {
    private(set) var panel: InputMonitoringPanel?
    private var observation: Task<Void, Never>?
    private var deadline = ContinuousClock.now
    private var previousTarget: CGRect?
    private var previousList: CGRect?
    private var previousScreens: [CGRect] = []

    func begin(model: AppModel, url: URL = Bundle.main.bundleURL) {
        stop()
        guard !model.isPermissionGranted, url.isFileURL, url.pathExtension == "app" else { return }
        let helper = InputMonitoringPanel(appURL: url)
        helper.dismiss = { [weak self] in self?.stop() }
        helper.didEndDrag = { [weak model] in model?.checkGuidePermission() }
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
        panel?.card.onDrag = nil
        panel?.didEndDrag = nil
        panel?.updateDrag(nil)
        panel?.orderOut(nil)
        panel = nil
        previousTarget = nil
        previousList = nil
    }

    private func update(model: AppModel) {
        guard let panel, !model.isPermissionGranted else { stop(); return }
        guard let app = NSWorkspace.shared.frontmostApplication,
              app.bundleIdentifier == "com.apple.systempreferences" else {
            if previousTarget != nil || ContinuousClock.now >= deadline { stop() }
            return
        }
        guard let top = Self.settingsWindow(pid: app.processIdentifier) else {
            panel.follow(nil)
            panel.orderOut(nil)
            if ContinuousClock.now >= deadline { stop() }
            return
        }
        let screens = NSScreen.screens.map(\.visibleFrame)
        let list = Self.listFrame(pid: app.processIdentifier, settings: top)
        guard let frame = InputMonitoringPanel.placement(settings: top, screens: screens, list: list) else {
            panel.follow(nil)
            panel.orderOut(nil)
            return
        }
        // Preserve manual placement until the target moves or displays change.
        let offscreen = NSEvent.pressedMouseButtons == 0 && !screens.contains { $0.contains(panel.frame) }
        if previousTarget != top || previousList != list || previousScreens != screens || offscreen {
            panel.setFrame(frame, display: false)
            previousList = list
            previousTarget = top
            previousScreens = screens
        }
        if !panel.isVisible { panel.orderFrontRegardless() }
        panel.follow(list)
    }

    // Window bounds alone do not tell us how many apps are in the list.
    // Use structural metadata only when already available. Never read row
    // labels or values, request trust, or assume that an arbitrary list is it.
    private static func listFrame(pid: pid_t, settings: CGRect) -> CGRect? {
        guard AXIsProcessTrusted(), let height = NSScreen.screens.first?.frame.maxY else { return nil }
        let app = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(app, 0.05)
        func attribute(_ node: AXUIElement, _ key: String) -> CFTypeRef? {
            var value: CFTypeRef?
            guard AXUIElementCopyAttributeValue(node, key as CFString, &value) == .success else { return nil }
            return value
        }
        guard let window = (attribute(app, "AXWindows") as? [AXUIElement])?.first,
              let title = attribute(window, "AXTitle") as? String,
              ["Input Monitoring", "入力監視"].contains(title) else { return nil }
        func find(_ node: AXUIElement, depth: Int) -> CGRect? {
            guard depth < 12, let role = attribute(node, "AXRole") as? String else { return nil }
            if role == "AXOutline" {
                var rect = CGRect.zero
                guard let raw = attribute(node, "AXFrame"), CFGetTypeID(raw) == AXValueGetTypeID(),
                      AXValueGetValue(raw as! AXValue, .cgRect, &rect) else { return nil }
                rect.origin.y = height - rect.maxY
                guard rect.width >= 300, rect.height >= 26, settings.contains(rect),
                      rect.minX > settings.minX + 140 else { return nil }
                return rect
            }
            guard ["AXWindow", "AXGroup", "AXSplitGroup", "AXScrollArea"].contains(role),
                  let children = attribute(node, "AXChildren") as? [AXUIElement] else { return nil }
            for child in children {
                if let frame = find(child, depth: depth + 1) { return frame }
            }
            return nil
        }
        return find(window, depth: 0)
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
