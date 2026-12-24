import AppKit
import SwiftUI
import XCTest
@testable import KeyLensCore

@MainActor
final class BrandingRenderTests: XCTestCase {
    // MARK: - Brand assets

    func testBrandAssetsLoadNewIconAndTemplateMenuBarImage() throws {
        let icon = BrandAssets.appIconImage()
        XCTAssertGreaterThan(icon.size.width, 0)
        XCTAssertGreaterThan(icon.size.height, 0)
        let iconURL = try XCTUnwrap(BrandAssets.appIconURL())
        let rep = try XCTUnwrap(NSBitmapImageRep(data: try Data(contentsOf: iconURL)))
        XCTAssertEqual(rep.pixelsWide, 1024)
        XCTAssertEqual(rep.pixelsHigh, 1024)

        let menuBar = BrandAssets.menuBarImage()
        XCTAssertTrue(menuBar.isTemplate, "menu bar icon must adapt to light/dark as a template image")
        XCTAssertEqual(menuBar.size.width, 18, accuracy: 0.01)
        XCTAssertEqual(menuBar.size.height, 18, accuracy: 0.01)
        XCTAssertFalse(menuBar.representations.isEmpty)
        let bitmap = try XCTUnwrap(menuBar.representations.compactMap { $0 as? NSBitmapImageRep }.first)
        XCTAssertGreaterThan(bitmap.pixelsWide, 0)
        XCTAssertGreaterThan(bitmap.pixelsHigh, 0)

        XCTAssertFalse(AppInfo.version.isEmpty)
        XCTAssertFalse(AppInfo.build.isEmpty)
    }

    func testKeyLensIconHasBlackSquareRainbowLensAndKeycap() throws {
        let url = try XCTUnwrap(BrandAssets.appIconURL())
        let rep = try XCTUnwrap(NSBitmapImageRep(data: try Data(contentsOf: url)))
        let width = rep.pixelsWide
        let height = rep.pixelsHigh
        XCTAssertEqual(width, 1024)
        XCTAssertEqual(height, 1024)

        // Transparent margin outside the rounded square.
        let corner = try XCTUnwrap(srgb(rep.colorAt(x: 4, y: 4)))
        XCTAssertLessThan(corner.alpha, 0.05)

        // Borderless dark obsidian rounded square: outer perimeter stays dark with no colored frame ring.
        for point in [(512, 74), (74, 240), (950, 512), (480, 910)] {
            let sample = try XCTUnwrap(srgb(rep.colorAt(x: point.0, y: point.1)))
            XCTAssertGreaterThan(sample.alpha, 0.95)
            XCTAssertLessThan(
                max(sample.red, sample.green, sample.blue),
                0.12,
                "borderless rounded-square margin at \(point) should stay dark obsidian"
            )
        }
        let outsideDark = try XCTUnwrap(srgb(rep.colorAt(x: 950, y: 512)))

        // Subtle abstract scale-reference key flanking the lens on the home-row axis.
        let flankingKey = try XCTUnwrap(srgb(rep.colorAt(x: 850, y: 466)))
        XCTAssertGreaterThan(
            flankingKey.luminance,
            outsideDark.luminance + 0.06,
            "abstract flanking home-row key should provide subtle scale contrast outside the lens"
        )

        // Enlarged solid pastel-rainbow lens ring around the 3D glass dome.
        let lensRimTop = try XCTUnwrap(srgb(rep.colorAt(x: 480, y: 168)))
        let lensRimLeft = try XCTUnwrap(srgb(rep.colorAt(x: 182, y: 466)))
        let lensRimRight = try XCTUnwrap(srgb(rep.colorAt(x: 778, y: 466)))
        XCTAssertGreaterThan(lensRimTop.saturation, 0.15, "lens ring top should be pastel rainbow colored")
        XCTAssertGreaterThan(lensRimLeft.saturation, 0.18, "lens ring left should be pastel rainbow colored")
        XCTAssertGreaterThan(lensRimRight.saturation, 0.14, "lens ring right should be pastel rainbow colored")
        XCTAssertGreaterThan(
            abs(lensRimLeft.red - lensRimRight.red)
                + abs(lensRimLeft.green - lensRimRight.green)
                + abs(lensRimLeft.blue - lensRimRight.blue),
            0.35,
            "lens ring should transition smoothly across pastel rainbow hues"
        )

        // 3D optical glass dome specular reflection vs. dark lens interior well.
        let domeGlare = try XCTUnwrap(srgb(rep.colorAt(x: 295, y: 290)))
        let lensWellDark = try XCTUnwrap(srgb(rep.colorAt(x: 610, y: 590)))
        XCTAssertGreaterThan(domeGlare.luminance, 0.65, "convex glass dome should show an upper-left specular reflection")
        XCTAssertLessThan(domeGlare.saturation, 0.15, "glass specular highlight should read as neutral optical glare")
        XCTAssertLessThan(lensWellDark.luminance, 0.28, "dark optical interior well should provide contrast around the focal keycap")

        // Magnified home-position keycap inside the glass dome (solid pastel rainbow + dark cutout homing bar).
        let keycapLowerLeft = try XCTUnwrap(srgb(rep.colorAt(x: 405, y: 495)))
        let keycapUpperRight = try XCTUnwrap(srgb(rep.colorAt(x: 550, y: 420)))
        XCTAssertGreaterThan(keycapLowerLeft.saturation, 0.15, "magnified keycap should carry pastel rainbow hues")
        XCTAssertGreaterThan(keycapUpperRight.saturation, 0.15, "magnified keycap should carry pastel rainbow hues")
        XCTAssertGreaterThan(keycapUpperRight.luminance, lensWellDark.luminance + 0.50, "magnified keycap should stand out clearly from the dark lens well")
        XCTAssertGreaterThan(
            abs(keycapLowerLeft.red - keycapUpperRight.red)
                + abs(keycapLowerLeft.green - keycapUpperRight.green)
                + abs(keycapLowerLeft.blue - keycapUpperRight.blue),
            0.30,
            "magnified keycap should transition across pastel rainbow hues"
        )
        let homingBar = try XCTUnwrap(srgb(rep.colorAt(x: 480, y: 530)))
        XCTAssertLessThan(
            homingBar.luminance,
            keycapLowerLeft.luminance - 0.20,
            "magnified home-position keycap should feature a distinct homing bar cutout"
        )

        // Abstract solid pastel-rainbow dot handle at 45° bottom-right, cleanly separated from the lens ring.
        let dotHandle = try XCTUnwrap(srgb(rep.colorAt(x: 780, y: 766)))
        let gapBetweenLensAndDot = try XCTUnwrap(srgb(rep.colorAt(x: 722, y: 708)))
        XCTAssertGreaterThan(dotHandle.saturation, 0.20, "abstract dot handle should be pastel rainbow colored")
        XCTAssertGreaterThan(dotHandle.luminance, 0.65, "abstract dot handle should be clearly visible")
        XCTAssertLessThan(gapBetweenLensAndDot.luminance, 0.15, "dot handle should sit cleanly detached from the lens ring")
    }

    func testKeyLensIconRemainsLegibleAtSmallSizes() throws {
        let icon = BrandAssets.appIconImage()
        for dimension in [16, 32] {
            let scaled = try XCTUnwrap(downsample(icon, to: dimension))
            XCTAssertEqual(scaled.pixelsWide, dimension)
            XCTAssertEqual(scaled.pixelsHigh, dimension)

            // Corners remain transparent outside the rounded square silhouette.
            let corner = try XCTUnwrap(srgb(scaled.colorAt(x: 0, y: 0)))
            XCTAssertLessThan(corner.alpha, 0.1, "\(dimension)px corner should stay transparent")

            // Enlarged solid pastel rainbow lens ring stays legible after downscaling.
            let lensTopX = Int(round(Double(dimension) * 0.469))
            let lensTopY = Int(round(Double(dimension) * 0.165))
            let lensRing = try XCTUnwrap(srgb(scaled.colorAt(x: lensTopX, y: lensTopY)))
            XCTAssertGreaterThan(lensRing.luminance, 0.45, "\(dimension)px pastel rainbow lens ring should stay bright and clear")
            XCTAssertGreaterThan(lensRing.saturation, 0.12, "\(dimension)px pastel rainbow lens ring should preserve hue")

            // Magnified focal keycap near center remains clearly brighter than the dark borderless margin.
            let focalX = Int(round(Double(dimension) * 0.47))
            let focalY = Int(round(Double(dimension) * 0.455))
            let darkX = Int(round(Double(dimension) * 0.92))
            let darkY = Int(round(Double(dimension) * 0.50))
            let focal = try XCTUnwrap(srgb(scaled.colorAt(x: focalX, y: focalY)))
            let darkField = try XCTUnwrap(srgb(scaled.colorAt(x: darkX, y: darkY)))
            XCTAssertGreaterThan(
                focal.luminance,
                darkField.luminance + 0.45,
                "\(dimension)px magnified keycap should remain clearly distinguishable from the dark obsidian field"
            )
            XCTAssertGreaterThan(
                colorfulPixelRatio(scaled, step: 1, minSaturation: 0.14),
                0.20,
                "\(dimension)px icon should preserve pastel rainbow lens and keycap accents"
            )
        }
    }

    // MARK: - Offscreen renders (monochrome theme)

    func testSettingsAndPermissionViewsRenderOffscreenInLightAndDark() throws {
        let (defaults, suite) = makeIsolatedDefaults()
        defer { defaults.removePersistentDomain(forName: suite) }
        let model = AppModel(
            defaults: defaults,
            permission: StaticInputMonitoringPermission(status: .denied),
            keyboardMonitor: NoopKeyboardMonitor(),
            rawHIDTransport: MockRawHIDTransport(),
            fadeScheduler: ManualFadeScheduler(),
            karabinerFileURL: nil,
            previewMode: false,
            sourceProbeDelay: 0.01,
            cornixReportCounter: MockCornixKeyboardReportCounter()
        )
        defer { model.stop() }

        model.loginItem = LoginItem(service: nil)
        for tab in SettingsTab.allCases {
            let light = try XCTUnwrap(render(SettingsView(model: model, tab: tab), size: CGSize(width: 840, height: 620)))
            let dark = try XCTUnwrap(render(SettingsView(model: model, tab: tab), size: CGSize(width: 840, height: 620), appearance: .darkAqua))
            XCTAssertGreaterThan(light.pixelsWide, 0)
            XCTAssertGreaterThan(light.pixelsHigh, 0)
            let lightLum = averageLuminance(light)
            let darkLum = averageLuminance(dark)
            XCTAssertGreaterThan(lightLum, darkLum + 0.25, "\(tab.rawValue) should follow light/dark monochrome palette")
        }

        let about = try XCTUnwrap(render(SettingsView(model: model, tab: .about), size: CGSize(width: 840, height: 620)))
        XCTAssertGreaterThan(colorfulPixelRatio(about), 0.001, "about pane should show the rainbow brand icon")

        let guideLight = try XCTUnwrap(render(PermissionGuideView(model: model, onClose: {}), size: PermissionGuideView.size))
        let guideDark = try XCTUnwrap(render(PermissionGuideView(model: model, onClose: {}), size: PermissionGuideView.size, appearance: .darkAqua))
        XCTAssertGreaterThan(averageLuminance(guideLight), averageLuminance(guideDark) + 0.2)

        let settingsLight = try XCTUnwrap(render(SettingsView(model: model, tab: .integrations), size: CGSize(width: 840, height: 620)))
        XCTAssertGreaterThan(nonBackgroundPixelRatio(settingsLight), 0.02)
    }

    func testOverlayPreviewRendersOffscreenForStandardAndCustomLayouts() throws {
        for preview in ["standard", "us", "custom", "cornix"] {
            let (defaults, suite) = makeIsolatedDefaults("overlay-\(preview)")
            defer { defaults.removePersistentDomain(forName: suite) }
            let permission = StaticInputMonitoringPermission(status: .granted)
            let model = AppModel(
                defaults: defaults,
                permission: permission,
                keyboardMonitor: NoopKeyboardMonitor(),
                rawHIDTransport: MockRawHIDTransport(),
                fadeScheduler: ManualFadeScheduler(),
                karabinerFileURL: nil,
                previewMode: true,
                sourceProbeDelay: 0.01,
                cornixReportCounter: MockCornixKeyboardReportCounter()
            )
            let layout: LayoutPresetID = {
                switch preview {
                case "us": return .standardUS
                case "custom": return .custom
                case "cornix": return .cornixLP42
                default: return .standardJIS
                }
            }()
            model.configurePreview(layoutID: layout)
            defer { model.stop() }
            XCTAssertTrue(model.isOverlayShown, "\(preview) preview should force overlay visible")
            XCTAssertFalse(model.presentations.isEmpty)
            let size = model.currentGeometry.canvasSizePoints()
            let rep = try XCTUnwrap(render(KeyboardOverlayView(model: model), size: size))
            XCTAssertGreaterThan(rep.pixelsWide, 0)
            XCTAssertGreaterThan(rep.pixelsHigh, 0)
            XCTAssertGreaterThan(model.presentations.count, 0)
        }
    }

    // MARK: - Built app launch smoke test

    /// Developer/QA helper: writes README and release screenshots to
    /// `KEYLENS_SCREENSHOT_DIR` (for example `~/Downloads/KeyLens-screenshots`).
    /// Skipped in normal test runs.
    func testExportScreenshotsWhenRequested() throws {
        guard let directory = ProcessInfo.processInfo.environment["KEYLENS_SCREENSHOT_DIR"],
              !directory.isEmpty else {
            throw XCTSkip("Set KEYLENS_SCREENSHOT_DIR to export screenshots")
        }
        let output = URL(fileURLWithPath: directory, isDirectory: true)
        try FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)

        let (defaults, suite) = makeIsolatedDefaults("screenshots")
        defer { defaults.removePersistentDomain(forName: suite) }
        let model = AppModel(
            defaults: defaults,
            permission: StaticInputMonitoringPermission(status: .granted),
            keyboardMonitor: NoopKeyboardMonitor(),
            rawHIDTransport: MockRawHIDTransport(),
            fadeScheduler: ManualFadeScheduler(),
            karabinerFileURL: nil,
            previewMode: false,
            sourceProbeDelay: 0.01,
            cornixReportCounter: MockCornixKeyboardReportCounter()
        )
        defer { model.stop() }

        model.loginItem = LoginItem(service: nil)
        for tab in SettingsTab.allCases {
            let name = "settings-\(tab.rawValue)"
            try writePNG(
                render(SettingsView(model: model, tab: tab), size: CGSize(width: 840, height: 620), appearance: .aqua),
                to: output.appendingPathComponent("\(name)-light.png")
            )
            try writePNG(
                render(SettingsView(model: model, tab: tab), size: CGSize(width: 840, height: 620), appearance: .darkAqua),
                to: output.appendingPathComponent("\(name)-dark.png")
            )
        }

        model.isPaused = true
        try writePNG(
            render(SettingsView(model: model, tab: .privacy), size: CGSize(width: 840, height: 620), appearance: .darkAqua),
            to: output.appendingPathComponent("settings-privacy-paused.png")
        )
        model.isPaused = false

        let (deniedDefaults, deniedSuite) = makeIsolatedDefaults("screenshots-denied")
        defer { deniedDefaults.removePersistentDomain(forName: deniedSuite) }
        let guidePermission = StaticInputMonitoringPermission(status: .denied)
        let deniedModel = AppModel(
            defaults: deniedDefaults,
            permission: guidePermission,
            keyboardMonitor: NoopKeyboardMonitor(),
            rawHIDTransport: MockRawHIDTransport(),
            fadeScheduler: ManualFadeScheduler(),
            karabinerFileURL: nil,
            previewMode: false,
            sourceProbeDelay: 0.01,
            cornixReportCounter: MockCornixKeyboardReportCounter()
        )
        defer { deniedModel.stop() }
        try writePNG(
            render(PermissionGuideView(model: deniedModel, onClose: {}), size: PermissionGuideView.size, appearance: .aqua),
            to: output.appendingPathComponent("permission-guide-light.png")
        )
        try writePNG(
            render(PermissionGuideView(model: deniedModel, onClose: {}), size: PermissionGuideView.size, appearance: .darkAqua),
            to: output.appendingPathComponent("permission-guide-dark.png")
        )

        guidePermission.status = .unknown
        deniedModel.refreshPermissions()
        try writePNG(
            render(PermissionGuideView(model: deniedModel, onClose: {}), size: PermissionGuideView.size, appearance: .aqua),
            to: output.appendingPathComponent("permission-first-light.png")
        )
        try writePNG(
            render(PermissionGuideView(model: model, onClose: {}), size: PermissionGuideView.size, appearance: .darkAqua),
            to: output.appendingPathComponent("permission-ready-dark.png")
        )

        for (preview, filename) in [
            ("standard", "overlay-standard-jis.png"),
            ("us", "overlay-standard-us.png"),
            ("custom", "overlay-custom-json.png"),
            ("cornix", "overlay-cornix-lp.png")
        ] {
            let (previewDefaults, previewSuite) = makeIsolatedDefaults("screenshots-\(preview)")
            defer { previewDefaults.removePersistentDomain(forName: previewSuite) }
            let previewModel = AppModel(
                defaults: previewDefaults,
                permission: StaticInputMonitoringPermission(status: .granted),
                keyboardMonitor: NoopKeyboardMonitor(),
                rawHIDTransport: MockRawHIDTransport(),
                fadeScheduler: ManualFadeScheduler(),
                karabinerFileURL: nil,
                previewMode: true,
                sourceProbeDelay: 0.01,
                cornixReportCounter: MockCornixKeyboardReportCounter()
            )
            let layout: LayoutPresetID
            switch preview {
            case "us": layout = .standardUS
            case "custom": layout = .custom
            case "cornix": layout = .cornixLP42
            default: layout = .standardJIS
            }
            previewModel.configurePreview(layoutID: layout)
            defer { previewModel.stop() }
            let size = previewModel.currentGeometry.canvasSizePoints()
            let rep = try XCTUnwrap(renderInWindow(KeyboardOverlayView(model: previewModel), size: size))
            try writeCompositeOverlay(rep, size: size, to: output.appendingPathComponent(filename))
        }

        if let iconURL = BrandAssets.appIconURL() {
            try? FileManager.default.removeItem(at: output.appendingPathComponent("keylens-icon.png"))
            try FileManager.default.copyItem(at: iconURL, to: output.appendingPathComponent("keylens-icon.png"))
        }
    }

    private func writePNG(_ rep: NSBitmapImageRep?, to url: URL) throws {
        let rep = try XCTUnwrap(rep, "render failed for \(url.lastPathComponent)")
        let data = try XCTUnwrap(rep.representation(using: .png, properties: [:]))
        try data.write(to: url)
    }

    private func renderInWindow<V: View>(
        _ view: V,
        size: CGSize,
        appearance: NSAppearance.Name = .aqua
    ) -> NSBitmapImageRep? {
        let hosting = NSHostingView(rootView: view)
        hosting.frame = NSRect(origin: .zero, size: size)
        let window = NSWindow(
            contentRect: NSRect(origin: .zero, size: size),
            styleMask: [.borderless],
            backing: .buffered,
            defer: false
        )
        window.isOpaque = false
        window.backgroundColor = .clear
        window.hasShadow = false
        window.appearance = NSAppearance(named: appearance)
        window.contentView = hosting
        window.setFrameOrigin(NSPoint(x: 120, y: 120))
        window.orderFrontRegardless()
        hosting.layoutSubtreeIfNeeded()
        hosting.displayIfNeeded()
        RunLoop.main.run(until: Date().addingTimeInterval(0.25))
        let rep = hosting.bitmapImageRepForCachingDisplay(in: hosting.bounds)
        if let rep {
            hosting.cacheDisplay(in: hosting.bounds, to: rep)
        }
        window.orderOut(nil)
        return rep
    }

    private func writeCompositeOverlay(_ rep: NSBitmapImageRep, size: CGSize, to url: URL) throws {
        let canvas = NSImage(size: size)
        canvas.lockFocus()
        let rect = NSRect(origin: .zero, size: size)
        NSGradient(colors: [
            NSColor(calibratedRed: 0.09, green: 0.10, blue: 0.14, alpha: 1),
            NSColor(calibratedRed: 0.16, green: 0.18, blue: 0.24, alpha: 1),
            NSColor(calibratedRed: 0.08, green: 0.08, blue: 0.10, alpha: 1)
        ])?.draw(in: rect, angle: 25)
        let image = NSImage(size: size)
        image.addRepresentation(rep)
        image.draw(in: rect, from: .zero, operation: .sourceOver, fraction: 1)
        canvas.unlockFocus()
        let tiff = try XCTUnwrap(canvas.tiffRepresentation)
        let final = try XCTUnwrap(NSBitmapImageRep(data: tiff))
        try writePNG(final, to: url)
    }

    // MARK: - Built app launch smoke test

    func testBuiltAppBundleExistsHasIconAndLaunchesInPreviewMode() throws {
        let packageRoot = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        let app = packageRoot.appendingPathComponent("dist/KeyLens.app")
        let envForce = ProcessInfo.processInfo.environment["KEYLENS_TEST_BUILT_APP"] == "1"
        guard FileManager.default.fileExists(atPath: app.path) else {
            if envForce {
                XCTFail("dist/KeyLens.app is missing")
            }
            throw XCTSkip("dist/KeyLens.app has not been built yet; run scripts/build-app.sh first")
        }

        let infoURL = app.appendingPathComponent("Contents/Info.plist")
        let info = try XCTUnwrap(NSDictionary(contentsOf: infoURL))
        XCTAssertEqual(info["CFBundleIdentifier"] as? String, "com.yukurust.keylens")
        XCTAssertEqual(info["CFBundleIconFile"] as? String, "KeyLens")
        // Regular app registration (not LSUIElement) so LaunchServices,
        // Spotlight, and Raycast include KeyLens in app search.
        XCTAssertNotEqual(info["LSUIElement"] as? Bool, true)
        XCTAssertEqual(info["LSUIElement"] as? Bool ?? false, false)
        let iconURL = app.appendingPathComponent("Contents/Resources/KeyLens.icns")
        let iconData = try Data(contentsOf: iconURL)
        XCTAssertGreaterThan(iconData.count, 10_000)

        let executable = app.appendingPathComponent("Contents/MacOS/KeyLens")
        XCTAssertTrue(FileManager.default.isExecutableFile(atPath: executable.path))

        let process = Process()
        process.executableURL = executable
        var environment = ProcessInfo.processInfo.environment
        environment["KEYLENS_PREVIEW"] = "standard"
        environment["KEYLENS_DISABLE_PERMISSION_ALERT"] = "1"
        let diagnosticsURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("KeyLensStatusItem-\(UUID().uuidString).json")
        defer { try? FileManager.default.removeItem(at: diagnosticsURL) }
        environment["KEYLENS_STATUS_ITEM_DIAGNOSTICS"] = diagnosticsURL.path
        process.environment = environment
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        try process.run()
        defer {
            if process.isRunning {
                process.terminate()
                process.waitUntilExit()
            }
        }
        Thread.sleep(forTimeInterval: 1.2)
        XCTAssertTrue(process.isRunning, "built KeyLens.app should stay running in preview mode")
        let runningApp = NSRunningApplication(processIdentifier: process.processIdentifier)
        XCTAssertEqual(
            runningApp?.activationPolicy,
            .accessory,
            "built KeyLens.app must run as a menu bar accessory without a Dock icon"
        )
        let diagnosticsData = try Data(contentsOf: diagnosticsURL)
        let diagnostics = try XCTUnwrap(
            JSONSerialization.jsonObject(with: diagnosticsData) as? [String: Any]
        )
        XCTAssertEqual(diagnostics["overlayShown"] as? Bool, true)
        XCTAssertEqual(diagnostics["hasStatusItem"] as? Bool, true)
        XCTAssertEqual(diagnostics["isVisible"] as? Bool, true)
        XCTAssertEqual(diagnostics["hasButton"] as? Bool, true)
        XCTAssertEqual(diagnostics["hasImage"] as? Bool, true)
        XCTAssertEqual(diagnostics["isTemplate"] as? Bool, true)
        XCTAssertEqual(diagnostics["imageWidth"] as? Double, 18)
        XCTAssertEqual(diagnostics["imageHeight"] as? Double, 18)
        XCTAssertEqual(diagnostics["buttonWindowAttached"] as? Bool, true)
        XCTAssertEqual(diagnostics["buttonWindowVisible"] as? Bool, true)
        let statusTitles = diagnostics["menuTitles"] as? [String] ?? []
        XCTAssertTrue(statusTitles.contains("設定…"))
        XCTAssertTrue(statusTitles.contains("終了"))
        process.terminate()
        process.waitUntilExit()
        XCTAssertFalse(process.isRunning)
    }

    // MARK: - Helpers

    private struct RGB {
        let red: Double
        let green: Double
        let blue: Double
        let alpha: Double

        var saturation: Double {
            let maxValue = max(red, green, blue)
            let minValue = min(red, green, blue)
            guard maxValue > 0 else { return 0 }
            return (maxValue - minValue) / maxValue
        }

        var luminance: Double {
            0.2126 * red + 0.7152 * green + 0.0722 * blue
        }
    }

    private func downsample(_ image: NSImage, to dimension: Int) -> NSBitmapImageRep? {
        guard let rep = NSBitmapImageRep(
            bitmapDataPlanes: nil,
            pixelsWide: dimension,
            pixelsHigh: dimension,
            bitsPerSample: 8,
            samplesPerPixel: 4,
            hasAlpha: true,
            isPlanar: false,
            colorSpaceName: .calibratedRGB,
            bytesPerRow: 0,
            bitsPerPixel: 0
        ) else {
            return nil
        }
        rep.size = NSSize(width: dimension, height: dimension)
        NSGraphicsContext.saveGraphicsState()
        defer { NSGraphicsContext.restoreGraphicsState() }
        guard let context = NSGraphicsContext(bitmapImageRep: rep) else { return nil }
        NSGraphicsContext.current = context
        context.imageInterpolation = .high
        image.draw(
            in: NSRect(x: 0, y: 0, width: dimension, height: dimension),
            from: .zero,
            operation: .copy,
            fraction: 1.0
        )
        context.flushGraphics()
        return rep
    }

    private func srgb(_ color: NSColor?) -> RGB? {
        guard let color = color?.usingColorSpace(.sRGB) else { return nil }
        return RGB(
            red: color.redComponent,
            green: color.greenComponent,
            blue: color.blueComponent,
            alpha: color.alphaComponent
        )
    }

    private func render<V: View>(
        _ view: V,
        size: CGSize,
        appearance: NSAppearance.Name = .aqua
    ) -> NSBitmapImageRep? {
        let hosting = NSHostingView(rootView: view)
        hosting.appearance = NSAppearance(named: appearance)
        hosting.frame = NSRect(origin: .zero, size: size)
        hosting.layoutSubtreeIfNeeded()
        hosting.displayIfNeeded()
        guard let rep = hosting.bitmapImageRepForCachingDisplay(in: hosting.bounds) else {
            return nil
        }
        hosting.cacheDisplay(in: hosting.bounds, to: rep)
        return rep
    }

    private func averageLuminance(_ rep: NSBitmapImageRep) -> Double {
        var total = 0.0
        var count = 0
        let step = max(1, min(rep.pixelsWide, rep.pixelsHigh) / 60)
        for y in stride(from: 0, to: rep.pixelsHigh, by: step) {
            for x in stride(from: 0, to: rep.pixelsWide, by: step) {
                guard let color = srgb(rep.colorAt(x: x, y: y)) else { continue }
                total += 0.2126 * color.red + 0.7152 * color.green + 0.0722 * color.blue
                count += 1
            }
        }
        return count > 0 ? total / Double(count) : 0
    }

    private func colorfulPixelRatio(_ rep: NSBitmapImageRep, step: Int = 6, minSaturation: Double = 0.3) -> Double {
        var colorful = 0
        var count = 0
        for y in stride(from: 0, to: rep.pixelsHigh, by: step) {
            for x in stride(from: 0, to: rep.pixelsWide, by: step) {
                guard let color = srgb(rep.colorAt(x: x, y: y)) else { continue }
                if color.saturation > minSaturation, color.alpha > 0.5 { colorful += 1 }
                count += 1
            }
        }
        return count > 0 ? Double(colorful) / Double(count) : 0
    }

    private func nonBackgroundPixelRatio(_ rep: NSBitmapImageRep) -> Double {
        guard let corner = srgb(rep.colorAt(x: rep.pixelsWide - 2, y: rep.pixelsHigh - 2)) else { return 0 }
        var different = 0
        var count = 0
        for y in stride(from: 0, to: rep.pixelsHigh, by: 8) {
            for x in stride(from: 0, to: rep.pixelsWide, by: 8) {
                guard let color = srgb(rep.colorAt(x: x, y: y)) else { continue }
                let delta = abs(color.red - corner.red) + abs(color.green - corner.green) + abs(color.blue - corner.blue)
                if delta > 0.08 { different += 1 }
                count += 1
            }
        }
        return count > 0 ? Double(different) / Double(count) : 0
    }
}
