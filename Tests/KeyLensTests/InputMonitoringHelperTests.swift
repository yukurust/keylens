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
            let card = try XCTUnwrap(panel.contentView?.subviews.compactMap { $0 as? ApplicationDragCard }.first)
            XCTAssertEqual(card.draggingItem().draggingFrame, card.bounds)
            let writer = try XCTUnwrap(card.draggingItem().item as? NSPasteboardWriting)
            let board = NSPasteboard.withUniqueName()
            defer { board.releaseGlobally() }
            XCTAssertTrue(board.writeObjects([writer]))
            let files = board.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL]
            XCTAssertEqual(files?.map(\.path), [url.path])
            XCTAssertTrue(board.types?.contains(.fileURL) == true)
        }
        XCTAssertTrue(ApplicationDragCard.operations.contains(.copy))
        XCTAssertTrue(ApplicationDragCard.operations.intersection([.move, .delete]).isEmpty)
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

    func testDragHintTracksListAndResetsOnCancellation() throws {
        let panel = InputMonitoringPanel(appURL: URL(fileURLWithPath: "/Applications/KeyLens.app"))
        defer { panel.updateDrag(nil); panel.close() }
        let screen = CGRect(x: -1440, y: 0, width: 1440, height: 1000)
        let settings = CGRect(x: -1220, y: 60, width: 740, height: 810)
        let list = CGRect(x: -970, y: 600, width: 470, height: 128)
        let frame = try XCTUnwrap(InputMonitoringPanel.placement(settings: settings, screens: [screen], list: list))
        XCTAssertEqual(frame.midX, list.midX)
        XCTAssertEqual(list.minY - frame.maxY, 36)
        panel.setFrame(frame, display: false)
        panel.follow(list)
        XCTAssertEqual(panel.instruction.stringValue, "上の一覧にドラッグ")
        XCTAssertNil(panel.highlight)
        panel.card.onDrag?(frame.origin)
        XCTAssertEqual(panel.instruction.stringValue, "一覧の中でドロップ")
        XCTAssertTrue(panel.card.ghost)
        let hint = try XCTUnwrap(panel.highlight)
        XCTAssertTrue(hint.ignoresMouseEvents)
        let moved = list.offsetBy(dx: 24, dy: -10)
        panel.follow(moved)
        XCTAssertEqual(hint.frame, moved)
        panel.card.onDrag?(CGPoint(x: moved.midX, y: moved.midY))
        XCTAssertTrue(try XCTUnwrap(hint.contentView as? DropHintView).inside)
        panel.card.onDrag?(nil)
        XCTAssertFalse(panel.card.ghost)
        XCTAssertFalse(hint.isVisible)
        XCTAssertNil(panel.highlight)
        panel.follow(nil)
        XCTAssertEqual(panel.instruction.stringValue, "入力監視の一覧にドラッグ")
        panel.card.onDrag?(frame.origin)
        XCTAssertNil(panel.highlight)
        XCTAssertEqual(panel.instruction.stringValue, "入力監視の一覧内でドロップ")
        panel.card.onDrag?(nil)
        XCTAssertFalse(panel.card.ghost)
        XCTAssertEqual(panel.instruction.stringValue, "入力監視の一覧にドラッグ")
    }

    func testUnknownListKeepsCardNearContentWithoutDefiningTarget() throws {
        let screen = CGRect(x: 0, y: 0, width: 2294, height: 1490)
        let settings = CGRect(x: 1444, y: 108, width: 740, height: 1240)
        let card = try XCTUnwrap(InputMonitoringPanel.placement(settings: settings, screens: [screen]))
        XCTAssertEqual(card.midX, 1930)
        XCTAssertEqual(settings.maxY - card.maxY, 364)
        let short = CGRect(x: 200, y: 100, width: 740, height: 480)
        let compact = try XCTUnwrap(InputMonitoringPanel.placement(settings: short, screens: [screen]))
        XCTAssertEqual(compact.minY, short.minY + 20)
        XCTAssertTrue(short.contains(compact))
    }

    func testPlacementUsesSettingsDisplayAndKeepsListClear() throws {
        let main = CGRect(x: 0, y: 40, width: 1280, height: 760)
        let left = CGRect(x: -1440, y: -80, width: 1440, height: 900)
        for x in [-1440, -740, 0, 580] {
            let settings = CGRect(x: x, y: 40, width: 700, height: 740)
            let placement = try XCTUnwrap(InputMonitoringPanel.placement(settings: settings, screens: [main, left]))
            XCTAssertTrue((x < 0 ? left : main).contains(placement))
            XCTAssertEqual(placement.midX, settings.midX + 116)
        }
        let compact = CGRect(x: 0, y: 0, width: 760, height: 600)
        let fallback = try XCTUnwrap(InputMonitoringPanel.placement(settings: compact, screens: [compact]))
        XCTAssertEqual(fallback.midX, compact.midX + 116)
        XCTAssertTrue(compact.contains(fallback))
        XCTAssertNil(InputMonitoringPanel.placement(settings: compact, screens: []))
    }
}
