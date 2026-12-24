import Observation
import ServiceManagement

@MainActor
protocol LoginItemService {
    var status: SMAppService.Status { get }
    func register() throws
    func unregister() throws
}

extension SMAppService: LoginItemService {}

@MainActor
@Observable
final class LoginItem {
    // A preview has no access to the user's login items.
    private let service: (any LoginItemService)?
    private(set) var status: SMAppService.Status
    private(set) var failed = false

    init(service: (any LoginItemService)?) {
        self.service = service
        status = service?.status ?? .notRegistered
    }

    // A fresh .app can report .notFound before its first registration.
    // Allow an explicit attempt, but never treat this as confirmed non-registration.
    var canToggle: Bool { status == .enabled || status == .notRegistered || status == .notFound }

    var guidance: String? {
        switch status {
        case .requiresApproval:
            return "承認待ちです。システム設定の「ログイン項目」で KeyLens を許可してください。"
        case .enabled, .notRegistered:
            return failed ? "設定を変更できませんでした。システム設定の「ログイン項目」を確認してください。" : nil
        case .notFound:
            return failed
                ? "登録できませんでした。システム設定の「ログイン項目」を確認してください。"
                : "ログイン項目が見つかりません。システム設定で登録状況を確認できます。"
        @unknown default:
            return "登録状態を確認できませんでした。システム設定の「ログイン項目」を確認してください。"
        }
    }

    func refresh() {
        guard let service else { return }
        status = service.status
        failed = false
    }

    func setEnabled(_ enabled: Bool) {
        guard let service else {
            status = enabled ? .enabled : .notRegistered
            return
        }
        // System Settings may have changed since the switch was drawn.
        refresh()
        guard canToggle, enabled != (status == .enabled) else { return }
        do {
            if enabled {
                try service.register()
            } else {
                try service.unregister()
            }
        } catch {
            failed = true
        }
        status = service.status
        if status == .notFound || (canToggle && enabled != (status == .enabled)) { failed = true }
    }
}
