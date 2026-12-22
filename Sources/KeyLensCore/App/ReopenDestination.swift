import AppKit

@MainActor
enum ReopenDestination {
    case permissionGuide, settings

    static func resolve(for model: AppModel) -> Self {
        model.refreshPermissions().isGranted || model.isPreviewMode ? .settings : .permissionGuide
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
