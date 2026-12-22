import AppKit
import Carbon.HIToolbox

enum PauseShortcut: String, CaseIterable {
    case p = "P", k = "K", s = "S", space = "Space"

    var spec: HotKeySpec {
        let key: Int = switch self {
        case .p: kVK_ANSI_P
        case .k: kVK_ANSI_K
        case .s: kVK_ANSI_S
        case .space: kVK_Space
        }
        return HotKeySpec(action: .togglePause, keyCode: UInt32(key),
                          modifiers: UInt32(controlKey | optionKey | cmdKey),
                          displayString: "⌃⌥⌘" + rawValue)
    }
}

struct InputContext {
    let secure: Bool
    let bundleID: String?

    @MainActor static func current(checkApp: Bool) -> Self {
        Self(secure: IsSecureEventInputEnabled(),
             bundleID: checkApp ? NSWorkspace.shared.frontmostApplication?.bundleIdentifier : nil)
    }

    func suppression(excluding apps: Set<String>) -> String? {
        if secure { return "セキュア入力中" }
        if !apps.isEmpty {
            guard let bundleID else { return "使用中のアプリを確認中" }
            if apps.contains(bundleID) { return "除外アプリを使用中" }
        }
        return nil
    }
}

extension AppModel {
    var isInputSuppressed: Bool { isPaused || automaticSuppression != nil }
    var privacyStatus: String {
        if isPaused { return "一時停止中" }
        if let automaticSuppression { return "自動停止中（\(automaticSuppression)）" }
        return modifiersOnly ? "修飾キーのみ表示" : "打鍵表示オン"
    }

    func refreshPrivacy() {
        guard let inputContext else { return }
        let reason = inputContext().suppression(excluding: excludedApps)
        if reason != automaticSuppression { automaticSuppression = reason }
    }

    // Check on delivery as well as while idle, including menu tracking.
    func observePrivacy() {
        inputContext = { [weak self] in
            InputContext.current(checkApp: self?.excludedApps.isEmpty == false)
        }
        refreshPrivacy()
        let timer = Timer(timeInterval: 0.1, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.refreshPrivacy() }
        }
        RunLoop.main.add(timer, forMode: .common)
        privacyTimer = timer
    }
}
