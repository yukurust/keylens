import SwiftUI

enum CornixAccent: String, Codable, CaseIterable {
    case automatic = "標準", blue = "青", green = "緑", orange = "オレンジ", pink = "ピンク"

    var color: Color {
        switch self {
        case .automatic: BrandPalette.overlayLayerTint
        case .blue: .blue
        case .green: .green
        case .orange: .orange
        case .pink: .pink
        }
    }
}

struct CornixStyle: Codable, Equatable {
    var name = ""
    var accent = CornixAccent.automatic

    static let key = "cornix.layerStyles"
    static func load(_ defaults: UserDefaults) -> [Int: Self] {
        guard let data = defaults.data(forKey: key) else { return [:] }
        return (try? JSONDecoder().decode([Int: Self].self, from: data)) ?? [:]
    }

    func title(_ fallback: String) -> String {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? fallback : trimmed
    }
}

/// Keep the comparison stable while ordinary keys are pressed on the same layer.
struct CornixChanges {
    private(set) var ids = Set<String>()
    private var previousLayer = 0

    mutating func update(layer: Int, before: [KeyPresentation], after: [KeyPresentation]) {
        guard layer != previousLayer else { return }
        previousLayer = layer
        ids.removeAll()
        guard layer != 0 else { return }
        let old = Dictionary(before.map { ($0.keyID, $0) }, uniquingKeysWith: { first, _ in first })
        for key in after where !key.isLayerActiveSource {
            guard let prior = old[key.keyID] else { continue }
            if key.mainLabel != prior.mainLabel || key.sublabel != prior.sublabel || key.isDisabled != prior.isDisabled {
                ids.insert(key.keyID)
            }
        }
    }
}

/// A display-only estimate. Raw matrix reports do not include firmware tap decisions.
@MainActor
final class CornixTapDelay {
    private(set) var pending: MatrixPosition?
    private var task: Task<Void, Never>?

    func cancel() {
        task?.cancel()
        task = nil
        pending = nil
    }

    func begin(_ position: MatrixPosition, activate: @escaping @MainActor () -> Void) {
        cancel()
        pending = position
        task = Task { [weak self] in
            do { try await Task.sleep(for: .milliseconds(200)) } catch { return }
            guard let self, !Task.isCancelled else { return }
            self.pending = nil
            self.task = nil
            activate()
        }
    }
}
