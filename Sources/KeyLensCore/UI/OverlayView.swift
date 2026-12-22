import SwiftUI

/// The JIS Return key is one closed reverse-L Shape. The top arm spans the full
/// 1.5u width for the first row; the lower arm is inset by 0.25u on the left.
public struct JISEnterShape: Shape {
    public init() {}

    public func path(in rect: CGRect) -> Path {
        let notchWidth = rect.width * (0.25 / 1.5)
        let midY = rect.minY + rect.height * 0.5
        var path = Path()
        path.move(to: CGPoint(x: rect.minX, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
        path.addLine(to: CGPoint(x: rect.minX + notchWidth, y: rect.maxY))
        path.addLine(to: CGPoint(x: rect.minX + notchWidth, y: midY))
        path.addLine(to: CGPoint(x: rect.minX, y: midY))
        path.closeSubpath()
        return path
    }
}

/// Rounded keycap outline rotated around its layout pivot. The shape is drawn
/// inside its axis-aligned bounding box so Liquid Glass receives the true
/// rotated outline of a uniform-size keycap instead of an enlarged,
/// axis-aligned view transform. This keeps every 1u key (including the rotated
/// Cornix LP thumb keys) the same physical size.
public struct KeyCapShape: Shape {
    public let metrics: LayoutGeometry.KeyCapRenderMetrics
    public let cornerRadius: CGFloat

    public init(metrics: LayoutGeometry.KeyCapRenderMetrics, cornerRadius: CGFloat) {
        self.metrics = metrics
        self.cornerRadius = cornerRadius
    }

    public func path(in rect: CGRect) -> Path {
        let unrotated = CGRect(origin: .zero, size: metrics.unrotatedSize)
        let base = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous).path(in: unrotated)
        let source = metrics.rotatedLocalBounds
        guard source.width > 0, source.height > 0, rect.width > 0, rect.height > 0 else {
            return Path()
        }
        let radians = metrics.rotationDegrees * .pi / 180
        let c = CGFloat(cos(radians))
        let s = CGFloat(sin(radians))
        let pivot = metrics.pivot
        let sx = rect.width / source.width
        let sy = rect.height / source.height
        // Rotate around the keycap-local pivot, then fit the rotated local
        // bounds into `rect`.
        let transform = CGAffineTransform(
            a: sx * c,
            b: sy * s,
            c: -sx * s,
            d: sy * c,
            tx: sx * ((1 - c) * pivot.x + s * pivot.y - source.minX) + rect.minX,
            ty: sy * (-s * pivot.x + (1 - c) * pivot.y - source.minY) + rect.minY
        )
        return base.applying(transform)
    }
}

/// One floating glass keycap. The outer panel has no background or border; only
/// individual key shapes receive `.glassEffect(_:in:)`.
struct KeyCapView: View {
    let key: KeyDefinition
    let presentation: KeyPresentation
    let metrics: LayoutGeometry.KeyCapRenderMetrics
    let center: CGPoint
    let unitSize: CGFloat
    let layerStyle: CornixStyle?
    let changed: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    var outlinesPress = false

    private var cornerRadius: CGFloat {
        min(
            unitSize * 0.17,
            min(metrics.unrotatedSize.width, metrics.unrotatedSize.height) * 0.26
        )
    }

    private var keyShape: AnyShape {
        switch key.shape {
        case .rect:
            return AnyShape(KeyCapShape(metrics: metrics, cornerRadius: cornerRadius))
        case .jisEnter:
            return AnyShape(JISEnterShape())
        }
    }

    private var glass: Glass {
        if presentation.isLayerActiveSource {
            return Glass.regular.tint(layerStyle?.accent.color ?? BrandPalette.overlayLayerTint)
        }
        if presentation.isPressed {
            return Glass.regular.tint(BrandPalette.overlayPressedTint)
        }
        return Glass.regular
    }

    private var mainFontSize: CGFloat {
        let heightFactor: CGFloat = key.h < 0.75 ? 0.25 : 0.31
        let length = presentation.mainLabel.count
        let lengthFactor: CGFloat = length >= 6 ? 0.72 : (length >= 4 ? 0.84 : 1.0)
        return max(8, unitSize * heightFactor * lengthFactor)
    }

    private var badgeFontSize: CGFloat {
        max(8, unitSize * 0.19)
    }

    var body: some View {
        ZStack(alignment: .topLeading) {
            VStack(spacing: max(1, unitSize * 0.025)) {
                Spacer(minLength: 0)
                Text(presentation.mainLabel)
                    .font(.system(size: mainFontSize, weight: .semibold, design: .rounded))
                    .foregroundStyle(presentation.isDisabled ? Color.secondary.opacity(0.85) : Color.primary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.45)
                if let sublabel = presentation.sublabel {
                    Text(sublabel)
                        .font(.system(size: badgeFontSize, weight: .bold, design: .rounded))
                        .foregroundStyle(Color.primary.opacity(0.92))
                        .padding(.horizontal, max(3, unitSize * 0.07))
                        .padding(.vertical, max(0.5, unitSize * 0.012))
                        .background(
                            Capsule(style: .continuous)
                                .fill(Color.primary.opacity(0.13))
                        )
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 2)
            .padding(.vertical, 1)
            .offset(
                x: key.shape == .jisEnter ? metrics.unrotatedSize.width * 0.085 : 0,
                y: key.shape == .jisEnter ? metrics.unrotatedSize.height * 0.25 : 0
            )
            .frame(width: metrics.unrotatedSize.width, height: metrics.unrotatedSize.height)
            .rotationEffect(
                .degrees(metrics.rotationDegrees),
                anchor: UnitPoint(
                    x: metrics.unrotatedSize.width > 0 ? metrics.pivot.x / metrics.unrotatedSize.width : 0.5,
                    y: metrics.unrotatedSize.height > 0 ? metrics.pivot.y / metrics.unrotatedSize.height : 0.5
                )
            )
            .offset(x: -metrics.rotatedLocalBounds.minX, y: -metrics.rotatedLocalBounds.minY)
        }
        .frame(width: metrics.rotatedSize.width, height: metrics.rotatedSize.height, alignment: .topLeading)
        .contentShape(keyShape)
        .glassEffect(glass, in: keyShape)
        .overlay {
            if let layerStyle {
                if presentation.isLayerActiveSource {
                    keyShape.stroke(Color.primary, lineWidth: 1.5)
                    keyShape.stroke(Color.primary, lineWidth: 1.2)
                        .padding(unitSize * 0.085)
                } else if changed {
                    keyShape.stroke(
                        layerStyle.accent.color.opacity(presentation.isDisabled ? 0.42 : 0.9),
                        lineWidth: presentation.isDisabled ? 1 : 2
                    )
                }
            }
            // Glass loses its tint in inactive windows. Keep the miniature readable.
            if outlinesPress && presentation.isPressed {
                keyShape.stroke(presentation.isLayerActiveSource ? BrandPalette.overlayLayerTint : Color.primary,
                                lineWidth: 3)
            }
        }
        .position(x: center.x, y: center.y)
        .animation(reduceMotion ? nil : .spring(response: 0.2, dampingFraction: 0.78), value: presentation.isPressed)
        .animation(reduceMotion ? nil : .easeOut(duration: 0.18), value: presentation.isLayerActiveSource)
        .animation(reduceMotion ? nil : .easeOut(duration: 0.18), value: presentation.mainLabel)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityText)
        .accessibilityValue(presentation.isLayerActiveSource ? "レイヤーの起点" : presentation.isPressed ? "押下中" : changed ? "割り当て変更" : "")
    }

    private var accessibilityText: String {
        if presentation.isLayerTap, let target = presentation.layerTarget {
            return "短押しで \(presentation.mainLabel)、長押し中はレイヤー \(target)"
        }
        if let sublabel = presentation.sublabel {
            return "\(presentation.mainLabel), \(sublabel)"
        }
        return presentation.mainLabel
    }
}

/// SwiftUI view hosted in the borderless transparent panel.
public struct KeyboardOverlayView: View {
    @ObservedObject private var model: AppModel

    public init(model: AppModel) {
        self.model = model
    }

    public var body: some View {
        KeyboardCanvas(
            preset: model.currentPreset,
            presentations: model.presentations,
            isVisible: !model.isInputSuppressed && (model.isOverlayShown || model.positionAdjustmentEnabled),
            suppressed: model.isInputSuppressed,
            style: model.activeLayoutID == .cornixLP42 ? model.cornixStyles[model.layerStatus.index, default: .init()] : nil,
            layerIndex: model.layerStatus.index,
            layerName: model.layerStatus.name,
            changedIDs: model.cornixChanges.ids
        )
        .allowsHitTesting(model.positionAdjustmentEnabled)
    }
}

/// Value-only rendering shared by the panel and the settings example.
struct KeyboardCanvas: View {
    let preset: KeyLayoutPreset
    let presentations: [KeyPresentation]
    let isVisible: Bool
    var suppressed = false
    var style: CornixStyle?
    var layerIndex = 0
    var layerName = ""
    var changedIDs = Set<String>()
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    var outlinesPress = false

    var body: some View {
        let geometry = LayoutGeometry(keys: preset.keys)
        let size = geometry.canvasSizePoints()
        let presentationsByID = Dictionary(
            presentations.map { ($0.keyID, $0) },
            uniquingKeysWith: { first, _ in first }
        )
        let spacing = geometry.glassContainerSpacing

        GlassEffectContainer(spacing: spacing) {
            ZStack(alignment: .topLeading) {
                if let style, layerIndex > 0 || !style.name.isEmpty {
                    Text("L\(layerIndex)  \(layerName)")
                        .font(.system(size: geometry.unitSize * 0.28, weight: .semibold, design: .rounded))
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                        .padding(.horizontal, 6)
                        .frame(width: geometry.unitSize * 2.6, height: geometry.unitSize * 0.75)
                        .glassEffect(.regular.tint(style.accent.color.opacity(0.32)), in: Capsule())
                        .position(x: size.width / 2, y: geometry.unitSize)
                }
                ForEach(preset.keys, id: \.id) { key in
                    let presentation = presentationsByID[key.id]
                        ?? KeyPresentation(keyID: key.id, mainLabel: key.defaultCode.replacingOccurrences(of: "KC_", with: ""))
                    let metrics = geometry.keyCapRenderMetrics(for: key)
                    let frame = geometry.rotatedKeycapFramePoints(for: key)
                    let center = CGPoint(x: frame.midX, y: frame.midY)
                    KeyCapView(
                        key: key,
                        presentation: presentation,
                        metrics: metrics,
                        center: center,
                        unitSize: geometry.unitSize,
                        layerStyle: style,
                        changed: changedIDs.contains(key.id),
                        outlinesPress: outlinesPress
                    )
                }
            }
            .frame(width: size.width, height: size.height, alignment: .topLeading)
        }
        .frame(width: size.width, height: size.height, alignment: .topLeading)
        .opacity(isVisible ? 1 : 0)
        .scaleEffect(isVisible || reduceMotion ? 1 : 0.965, anchor: .bottom)
        .blur(radius: isVisible || reduceMotion ? 0 : 4)
        .animation(reduceMotion ? nil : .easeOut(duration: 0.24), value: isVisible)
        .animation(reduceMotion ? nil : .easeOut(duration: 0.2), value: preset.presetId)
        .transaction { transaction in
            if reduceMotion || suppressed {
                transaction.animation = nil
                transaction.disablesAnimations = true
            }
        }
    }
}
