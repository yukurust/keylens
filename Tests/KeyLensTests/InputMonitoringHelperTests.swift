import AppKit
import XCTest
@testable import KeyLensCore

@MainActor
final class InputMonitoringHelperTests: XCTestCase {
    func testFileDropAndOperations() throws {
        // A private pasteboard models a file-only drop target without modifying Settings.
        let app = URL(fileURLWithPath: "/Applications/KeyLens.app", isDirectory: true)
        let alternate = URL(fileURLWithPath: "/Example Folder/KeyLens.app", isDirectory: true)
        for url in [app, alternate] {
            let panel = InputMonitoringPanel(appURL: url)
            defer { panel.close() }
            XCTAssertTrue(panel.styleMask.contains(.nonactivatingPanel))
            XCTAssertFalse(panel.canBecomeMain)
            XCTAssertFalse(panel.canBecomeKey)
            XCTAssertTrue(panel.isMovableByWindowBackground)
            let icon = try XCTUnwrap(panel.contentView?.subviews.compactMap { $0 as? ApplicationDragIcon }.first)
            let writer = try XCTUnwrap(icon.draggingItem().item as? NSPasteboardWriting)
            let board = NSPasteboard.withUniqueName()
            defer { board.releaseGlobally() }
            XCTAssertTrue(board.writeObjects([writer]))
            let files = board.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL]
            XCTAssertEqual(files?.map(\.path), [url.path])
            XCTAssertTrue(board.types?.contains(.fileURL) == true)
        }
        XCTAssertTrue(ApplicationDragIcon.operations.contains(.copy))
        XCTAssertTrue(ApplicationDragIcon.operations.intersection([.move, .delete]).isEmpty)
    }

    func testHelperDismissalAndGrantNeverRequestPermission() throws {
        let (defaults, suite) = makeIsolatedDefaults()
        defer { defaults.removePersistentDomain(forName: suite) }
        let permission = StaticInputMonitoringPermission(status: .denied)
        let model = AppModel(defaults: defaults, permission: permission, previewMode: true)
        let helper = InputMonitoringHelper()
        defer { helper.stop() }
        let url = URL(fileURLWithPath: "/Applications/KeyLens.app")
        helper.begin(model: model, url: url)
        let first = try XCTUnwrap(helper.panel)
        first.dismiss?()
        XCTAssertNil(helper.panel)
        helper.begin(model: model, url: url)
        XCTAssertNotNil(helper.panel)
        XCTAssertFalse(first === helper.panel)
        permission.status = .granted
        model.checkGuidePermission()
        helper.begin(model: model, url: url)
        XCTAssertNil(helper.panel)
        permission.status = .denied
        model.checkGuidePermission()
        helper.begin(model: model, url: url.appendingPathComponent("Contents"))
        XCTAssertNil(helper.panel)
        XCTAssertEqual(permission.requestCount, 0)
    }

    func testPlacementUsesSettingsDisplayAndKeepsListClear() throws {
        let main = CGRect(x: 0, y: 40, width: 1280, height: 760)
        let left = CGRect(x: -1440, y: -80, width: 1440, height: 900)
        for x in [-1440, -740, 0, 580] {
            let settings = CGRect(x: x, y: 40, width: 700, height: 740)
            let placement = try XCTUnwrap(InputMonitoringPanel.placement(settings: settings, screens: [main, left]))
            XCTAssertTrue((x < 0 ? left : main).contains(placement))
            XCTAssertFalse(placement.intersects(settings))
        }
        let compact = CGRect(x: 0, y: 0, width: 760, height: 600)
        let sidebar = try XCTUnwrap(InputMonitoringPanel.placement(settings: compact, screens: [compact]))
        XCTAssertLessThanOrEqual(sidebar.maxX, 230)
        XCTAssertTrue(compact.contains(sidebar))
        XCTAssertNil(InputMonitoringPanel.placement(settings: compact, screens: []))
    }
}
