import AppKit

@MainActor
enum ReopenDestination {
    case permissionGuide, settings

    static func resolve(for model: AppModel) -> Self {
        let status = model.refreshPermissions()
        if model.isPreviewMode { return .settings }
        // An explicit reopen after granting access should continue the existing guide.
        if let guide = PermissionGuideWindowController.shared.window as? PermissionPanel,
           guide.isVisible, guide.controls?.model === model {
            return .permissionGuide
        }
        return status.isGranted ? .settings : .permissionGuide
    }

    func show(model: AppModel) {
        switch self {
        case .permissionGuide:
            PermissionGuideWindowController.shared.show(model: model)
        case .settings:
            let controller = SettingsWindowController.shared
            if controller.window != nil {
                // Keep the user's tab and search query on repeated launches.
                controller.bringSettingsToFront()
            } else {
                controller.show(model: model)
            }
        }
    }
}
