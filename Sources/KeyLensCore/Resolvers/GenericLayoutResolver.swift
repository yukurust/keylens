import Foundation

/// Layer resolution result for generic/custom layouts.
public struct GenericLayerResolution: Equatable, Sendable {
    public let layer: Int
    public let source: LayerSource
    public let name: String
    /// Held keys currently acting as hold-layer sources (MO / LT).
    public let holdSourceKeyIDs: Set<String>

    public init(layer: Int, source: LayerSource, name: String, holdSourceKeyIDs: Set<String>) {
        self.layer = layer
        self.source = source
        self.name = name
        self.holdSourceKeyIDs = holdSourceKeyIDs
    }
}

/// Resolves generic standard (JIS / US), Magic Keyboard and custom JSON
/// layouts without requiring Vial or Karabiner. Every key's base binding is
/// `defaultCode`; optional `layers` override key bindings per layer with
/// `KC_TRNS` transparent fallback. A key may additionally define `hidUsage`
/// to bind an arbitrary physical HID usage to its action.
public struct GenericLayoutResolver: Sendable {
    public let preset: KeyLayoutPreset
    public let labelStyle: KeyboardLabelStyle

    public init(preset: KeyLayoutPreset) {
        self.preset = preset
        self.labelStyle = preset.effectiveLabelStyle
    }

    public var layerCount: Int {
        max(1, preset.layers?.count ?? 1)
    }

    public func layerName(at index: Int) -> String {
        guard let layers = preset.layers, index >= 0, index < layers.count else {
            return index == 0 ? "Base" : "Layer \(index)"
        }
        return layers[index].name
    }

    /// Physical HID usage for a key. Explicit `hidUsage` wins; otherwise the
    /// base binding's output key code is mapped back to its USB HID usage.
    public func hidUsage(for key: KeyDefinition) -> UInt32? {
        if let explicit = key.hidUsage {
            return explicit
        }
        let code = resolvedCode(for: key, layer: 0)
        let presentation = QMKKeycodeInterpreter.genericPresentation(
            for: code,
            shifted: false,
            style: labelStyle
        )
        guard let output = presentation.outputKeyCode else { return nil }
        return JISKeyTable.hidUsageByKeyCode[output]
    }

    /// Maps held HID usages to the key IDs that physically produced them.
    public func keyIDs(forHeldUsages usages: Set<UInt32>) -> Set<String> {
        var result = Set<String>()
        for key in preset.keys {
            guard let usage = hidUsage(for: key), usages.contains(usage) else { continue }
            result.insert(key.id)
        }
        return result
    }

    /// Resolves a key's binding at `layer`, walking down through transparent
    /// cells. Missing layer entries below layer 0 fall back to `defaultCode`.
    public func resolvedCode(for key: KeyDefinition, layer: Int) -> String {
        guard let layers = preset.layers, !layers.isEmpty else {
            return key.defaultCode
        }
        let start = max(0, min(layer, layers.count - 1))
        for candidate in stride(from: start, through: 0, by: -1) {
            if let raw = layers[candidate].keys[key.id] {
                if !QMKKeycodeInterpreter.parse(raw).isTransparent {
                    return raw
                }
            } else if candidate == 0 {
                return key.defaultCode
            }
        }
        return key.defaultCode
    }

    public func presentation(
        for key: KeyDefinition,
        layer: Int,
        shifted: Bool
    ) -> QMKKeyPresentation {
        QMKKeycodeInterpreter.genericPresentation(
            for: resolvedCode(for: key, layer: layer),
            shifted: shifted,
            style: labelStyle
        )
    }

    /// Computes the active layer from manual selection, held hold-layer keys
    /// and the optional F13–F19 fallback. Hold-layer chains use the same
    /// highest-active-layer semantics as Vial.
    public func resolveLayer(
        heldUsages: Set<UInt32>,
        fallbackLayers: [UInt32: Int],
        fallbackEnabled: Bool,
        manualLayer: Int,
        latchedLayers: Set<Int> = [],
        oneShotLayers: Set<Int> = [],
        defaultLayer: Int = 0
    ) -> GenericLayerResolution {
        let count = layerCount
        let clampedManual = max(0, min(manualLayer, max(0, count - 1)))
        let clampedDefault = max(0, min(defaultLayer, max(0, count - 1)))
        let clampedLatched = Set(latchedLayers.map { max(0, min($0, max(0, count - 1))) })
        let clampedOneShot = Set(oneShotLayers.map { max(0, min($0, max(0, count - 1))) })
        let heldKeyIDs = keyIDs(forHeldUsages: heldUsages)
        let keysByID = Dictionary(uniqueKeysWithValues: preset.keys.map { ($0.id, $0) })

        var activeLayers: Set<Int> = Set([clampedManual, clampedDefault])
            .union(clampedLatched)
            .union(clampedOneShot)
        var didUseHoldLayer = false
        let maxIterations = max(4, count * 2 + 2)
        for _ in 0..<maxIterations {
            let top = activeLayers.max() ?? 0
            var changed = false
            for keyID in heldKeyIDs {
                guard let key = keysByID[keyID] else { continue }
                let parsed = QMKKeycodeInterpreter.parse(resolvedCode(for: key, layer: top))
                guard parsed.isHoldLayer, let target = parsed.layerTarget else { continue }
                guard target >= 0, target < count else { continue }
                if activeLayers.insert(target).inserted {
                    changed = true
                    didUseHoldLayer = true
                }
            }
            if !changed { break }
        }

        var finalLayer = activeLayers.max() ?? clampedManual
        let latchedMax = clampedLatched
            .union(clampedOneShot)
            .union(Set([clampedDefault]))
            .max() ?? 0
        let isLatchedActive = finalLayer > 0 && finalLayer >= latchedMax && finalLayer != clampedManual
        var source: LayerSource
        if didUseHoldLayer {
            source = .binding
        } else if isLatchedActive {
            source = .binding
        } else if clampedManual > 0 {
            source = .manual
        } else {
            source = .base
        }

        // A key that explicitly binds a HID usage (for example a custom key
        // bound to F13 acting as TG(1)/TO(1)/OSL(1)/TT(1)) is authoritative.
        // Do not let the generic F13–F19 layer fallback override its state.
        let explicitHIDUsages = Set(preset.keys.compactMap(\.hidUsage))
        let eligibleFallbackLayers = fallbackLayers.filter { !explicitHIDUsages.contains($0.key) }
        if !didUseHoldLayer, finalLayer == 0, fallbackEnabled,
           let highest = eligibleFallbackLayers.values.max() {
            let clampedFallback = max(0, min(highest, max(0, count - 1)))
            if clampedFallback > 0 {
                finalLayer = clampedFallback
                source = .fnKeyFallback
            }
        }

        var holdSourceKeyIDs = Set<String>()
        if didUseHoldLayer {
            for keyID in heldKeyIDs {
                guard let key = keysByID[keyID] else { continue }
                let parsed = QMKKeycodeInterpreter.parse(resolvedCode(for: key, layer: finalLayer))
                guard parsed.isHoldLayer, let target = parsed.layerTarget else { continue }
                guard target >= 0, target < count else { continue }
                if activeLayers.contains(target) {
                    holdSourceKeyIDs.insert(keyID)
                }
            }
        }

        return GenericLayerResolution(
            layer: finalLayer,
            source: source,
            name: layerName(at: finalLayer),
            holdSourceKeyIDs: holdSourceKeyIDs
        )
    }
}
