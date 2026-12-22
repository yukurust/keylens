import SwiftUI

/// Resolve only the selected configuration. Live modifiers, device events and
/// the panel's pressed keys never enter the example.
struct KeyboardExample {
    let keys: [KeyPresentation]
    let sequence: [String]

    init(preset: KeyLayoutPreset, keymap: VialKeymap?, layer: Int) {
        let generic = GenericLayoutResolver(preset: preset)
        let vial = keymap.map { VialLayerResolver(keymap: $0) }
        let labels = preset.keys.map { key in
            let label = vial.map {
                QMKKeycodeInterpreter.presentation(for: $0.keycode(for: key, layer: layer), shifted: false)
            } ?? generic.presentation(for: key, layer: layer, shifted: false)
            let touchID = key.defaultCode == "touch_id"
            let disabled = touchID || label.isDisabled || label.isTransparent
            return KeyPresentation(
                keyID: key.id,
                mainLabel: touchID ? "Touch ID" : (disabled ? "—" : label.mainLabel),
                sublabel: label.sublabel,
                isDisabled: disabled,
                layerTarget: label.isHoldLayer ? label.layerTarget : nil
            )
        }
        keys = labels
        let enabled = labels.filter { !$0.isDisabled }
        let ordinary = enabled.filter { $0.layerTarget == nil }
        var sample = ["A", "S", "K"].compactMap { letter in
            ordinary.first { $0.mainLabel.uppercased() == letter }?.keyID
        }
        if sample.isEmpty { sample = ordinary.prefix(3).map(\.keyID) }
        if let source = enabled.first(where: { $0.layerTarget != nil }) {
            sample.append(source.keyID)
        }
        sequence = sample
    }

    func presentations(pressed: String?) -> [KeyPresentation] {
        keys.map { key in
            guard key.keyID == pressed else { return key }
            return KeyPresentation(
                keyID: key.keyID, mainLabel: key.mainLabel, sublabel: key.sublabel,
                isPressed: true, isLayerActiveSource: key.layerTarget != nil, layerTarget: key.layerTarget
            )
        }
    }
}

struct SettingsKeyboardPreview: View, Equatable {
    let preset: KeyLayoutPreset
    let keymap: VialKeymap?
    let layer: Int
    let delay: TimeInterval

    let theme: OverlayTheme
    let style: CornixStyle?

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var expanded = true
    @State private var playing = false
    @State private var pressed: String?
    @State private var faded = false

    nonisolated static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.theme == rhs.theme && lhs.style == rhs.style &&
        lhs.layer == rhs.layer && lhs.delay == rhs.delay && lhs.preset == rhs.preset && lhs.keymap == rhs.keymap
    }

    var body: some View {
        let example = KeyboardExample(preset: preset, keymap: keymap, layer: layer)
        VStack(spacing: 6) {
            HStack(spacing: 8) {
                Button {
                    playing = false
                    expanded.toggle()
                } label: {
                    Label("表示例", systemImage: expanded ? "chevron.down" : "chevron.right")
                }
                .buttonStyle(.plain)
                .font(BrandTypography.cardTitle)
                .accessibilityValue(expanded ? "展開中" : "折りたたみ中")
                Text("実際の入力は使いません")
                    .foregroundStyle(BrandPalette.textSecondary)
                Spacer(minLength: 0)
                Text(String(format: "フェード %.1f 秒", delay))
                    .monospacedDigit()
                Button {
                    expanded = true
                    playing.toggle()
                } label: {
                    Label(playing ? "停止" : "模擬打鍵を再生", systemImage: playing ? "stop.fill" : "play.fill")
                        .frame(width: 128)
                }
                .disabled(example.sequence.isEmpty)
                .help("模擬打鍵を再生・停止（⌥⌘P）")
                .keyboardShortcut("p", modifiers: [.command, .option])
            }
            .font(BrandTypography.cardCaption)
            if expanded {
                PreviewSurface(theme: theme) {
                    GeometryReader { bounds in
                        let size = LayoutGeometry(keys: preset.keys).canvasSizePoints()
                        let scale = min(1, bounds.size.width / max(1, size.width), bounds.size.height / max(1, size.height))
                        KeyboardCanvas(
                            preset: preset,
                            presentations: example.presentations(pressed: playing ? pressed : example.sequence.first),
                            isVisible: !playing || !faded,
                            style: style,
                            layerIndex: layer,
                            layerName: style?.title(keymap?.layerName(at: layer) ?? "") ?? "",
                            outlinesPress: true
                        )
                        .transaction { if reduceMotion { $0.disablesAnimations = true } }
                        .scaleEffect(scale)
                        .position(x: bounds.size.width / 2, y: bounds.size.height / 2)
                    }
                }
                .frame(height: 124)
                .allowsHitTesting(false)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("\(preset.name)、レイヤー \(layer) の表示例")
            }
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 8)
        .background(.thinMaterial)
        .overlay(alignment: .top) { Divider() }
        .onDisappear { playing = false }
        .task(id: Playback(playing: playing, delay: delay, sequence: example.sequence)) {
            faded = false
            pressed = nil
            guard playing else { return }
            do {
                for id in example.sequence {
                    pressed = id
                    try await Task.sleep(for: .milliseconds(430))
                    pressed = nil
                    if id != example.sequence.last { try await Task.sleep(for: .milliseconds(110)) }
                }
                try await Task.sleep(for: .seconds(delay))
                faded = true
                try await Task.sleep(for: .milliseconds(850))
                playing = false
            } catch { /* SwiftUI cancels playback on stop or configuration change. */ }
        }
    }

    private struct Playback: Equatable {
        let playing: Bool
        let delay: TimeInterval
        let sequence: [String]
    }
}

/// Liquid Glass requires a window surface. During offscreen layout, hosting
/// the glass container can prevent the entire settings pane from drawing.
private struct PreviewSurface<Content: View>: NSViewRepresentable {
    let theme: OverlayTheme
    @ViewBuilder let content: () -> Content

    final class Host: NSHostingView<Content?> {
        var keyboard: Content? {
            didSet { if window != nil { rootView = keyboard } }
        }

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            rootView = window == nil ? nil : keyboard
        }
    }

    func makeNSView(context: Context) -> Host {
        let host = Host(rootView: nil)
        host.sizingOptions = []
        return host
    }

    func updateNSView(_ host: Host, context: Context) {
        host.appearance = theme.appearance
        host.keyboard = content()
    }
}
