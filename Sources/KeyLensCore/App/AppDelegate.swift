import AppKit
import Foundation

@MainActor
public final class AppDelegate: NSObject, NSApplicationDelegate {
    private var panelController: PanelController?
    private var hotKeyManager: GlobalHotKeyManager?
    private var statusBarController: StatusBarController?

    public func applicationWillFinishLaunching(_ notification: Notification) {
        // The bundle is registered as a regular app (LSUIElement=false) so
        // LaunchServices/Spotlight/Raycast app search can find KeyLens.
        // Switch to an accessory process before any scene/window appears so it
        // stays a menu bar agent: no Dock icon and no Cmd+Tab entry.
        enforceAccessoryActivationPolicy()
        if let appearance = AppEnvironment.forcedAppearance {
            NSApp.appearance = NSAppearance(named: appearance)
        }
        // Create the menu bar status item explicitly instead of relying on
        // SwiftUI's MenuBarExtra scene timing.
        statusBarController = StatusBarController(model: AppEnvironment.model)
    }

    public func applicationDidFinishLaunching(_ notification: Notification) {
        // Keep the accessory policy enforced even if a launch path skipped
        // applicationWillFinishLaunching (e.g. unbundled `swift run`).
        enforceAccessoryActivationPolicy()
        let model = AppEnvironment.model
        if !model.isPreviewMode { model.observePrivacy() }
        model.start()
        // Accessory apps may never become active when the user leaves Settings.
        NSWorkspace.shared.notificationCenter.addObserver(
            self, selector: #selector(settingsDidDeactivate(_:)),
            name: NSWorkspace.didDeactivateApplicationNotification, object: nil
        )

        let controller = PanelController(model: model, positionStore: model.positionStore)
        panelController = controller
        model.attachPanelController(controller)

        if let previewLayout = AppEnvironment.previewLayout {
            // Dev-only visual preview; no real HID, no global hotkeys, no persistent settings.
            model.configurePreview(layoutID: previewLayout)
        } else {
            let hotKeys = GlobalHotKeyManager()
            hotKeys.onAction = { [weak model] action in
                guard let model else { return }
                switch action {
                case .toggleCornixHIDMonitoring:
                    model.cornixHIDMonitoringEnabled.toggle()
                case .togglePause:
                    model.isPaused.toggle()
                case .previousLayer:
                    model.selectPreviousManualLayer()
                case .nextLayer:
                    model.selectNextManualLayer()
                }
            }
            hotKeyManager = hotKeys
            model.registerShortcuts = { [weak model] in
                guard let model else { return }
                hotKeys.stop()
                hotKeys.start(pause: model.pauseShortcut.spec)
                model.pauseShortcutUnavailable = !hotKeys.registeredActions.contains(.togglePause)
                let shortcuts = HotKeyCatalog.specs
                    .map { $0.action == .togglePause ? model.pauseShortcut.spec : $0 }
                    .filter { hotKeys.registeredActions.contains($0.action) }
                    .map { "\($0.displayString)=\($0.action.title)" }
                    .joined(separator: " / ")
                model.updateHotKeyStatus("\(hotKeys.registrationStatus)（\(shortcuts)）")
            }
            model.registerShortcuts?()
        }

        if let tab = AppEnvironment.settingsTabOnLaunch {
            SettingsWindowController.shared.show(model: model, tab: tab)
        } else if model.shouldShowPermissionGuideOnLaunch {
            PermissionGuideWindowController.shared.show(model: model)
        }
        writeStatusItemDiagnosticsIfRequested()
        if ProcessInfo.processInfo.environment["KEYLENS_STATUS_ITEM_DIAGNOSTICS"] != nil {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { [weak self] in
                self?.writeStatusItemDiagnosticsIfRequested()
            }
        }
    }

    @objc private func settingsDidDeactivate(_ notification: Notification) {
        guard let app = notification.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication,
              app.bundleIdentifier == "com.apple.systempreferences" else { return }
        AppEnvironment.model.refreshPermissions()
        AppEnvironment.model.loginItem.refresh()
    }

    public func applicationDidBecomeActive(_ notification: Notification) {
        // Guard against any launch path or framework re-promoting the
        // accessory process back to a regular (Dock-visible) app.
        enforceAccessoryActivationPolicy()
        AppEnvironment.model.refreshPermissions()
        AppEnvironment.model.loginItem.refresh()
    }

    public func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        // A visible overlay is not a destination for an explicit reopen.
        let model = AppEnvironment.model
        ReopenDestination.resolve(for: model).show(model: model)
        return false
    }

    public func applicationWillTerminate(_ notification: Notification) {
        NSWorkspace.shared.notificationCenter.removeObserver(self)
        AppEnvironment.model.stop()
        hotKeyManager?.stop()
        statusBarController?.invalidate()
    }

    public func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        false
    }

    private func enforceAccessoryActivationPolicy() {
        if NSApp.activationPolicy() != .accessory {
            NSApp.setActivationPolicy(.accessory)
        }
    }

    private func writeStatusItemDiagnosticsIfRequested() {
        guard let path = ProcessInfo.processInfo.environment["KEYLENS_STATUS_ITEM_DIAGNOSTICS"],
              let controller = statusBarController else { return }
        var diagnostics = controller.diagnostics()
        diagnostics["loginItemStatus"] = AppEnvironment.model.loginItem.status.rawValue
        guard let data = try? JSONSerialization.data(
                withJSONObject: diagnostics,
                options: [.prettyPrinted, .sortedKeys]
              ) else { return }
        try? data.write(to: URL(fileURLWithPath: path), options: .atomic)
    }
}
