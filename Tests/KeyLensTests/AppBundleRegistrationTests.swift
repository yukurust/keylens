import Foundation
import XCTest
@testable import KeyLensCore

/// Regression tests for launching KeyLens as a regular app bundle that hides
/// its Dock icon at runtime. LaunchServices/Spotlight/Raycast only surface
/// regular apps (LSUIElement false/absent); an accessory process is achieved
/// with NSApp.setActivationPolicy(.accessory) during app launch.
@MainActor
final class AppBundleRegistrationTests: XCTestCase {
    private func packageRoot() -> URL {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
    }

    func testInfoPlistTemplateDoesNotMarkKeyLensAsUIElement() throws {
        let url = packageRoot().appendingPathComponent("scripts/Info.plist")
        let info = try XCTUnwrap(NSDictionary(contentsOf: url))
        XCTAssertEqual(info["CFBundleIdentifier"] as? String, "com.yukurust.keylens")
        XCTAssertEqual(info["CFBundleIconFile"] as? String, "KeyLens")
        // false or an absent key both let LaunchServices list the app.
        XCTAssertNotEqual(info["LSUIElement"] as? Bool, true)
        XCTAssertEqual(info["LSUIElement"] as? Bool ?? false, false)
    }
}
