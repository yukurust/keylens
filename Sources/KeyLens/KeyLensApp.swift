import AppKit
import KeyLensCore

@main
@MainActor
enum KeyLensApplication {
    // NSApplication.delegate is weak; keep the delegate alive for the whole run.
    private static var delegate: AppDelegate?

    static func main() {
        let application = NSApplication.shared
        // The bundle is a regular app (LSUIElement=false) for LaunchServices,
        // Spotlight, and Raycast. Hide the Dock icon before the run loop starts
        // and let AppDelegate own an explicit NSStatusItem for the menu bar.
        application.setActivationPolicy(.accessory)
        let appDelegate = AppDelegate()
        delegate = appDelegate
        application.delegate = appDelegate
        application.run()
    }
}
