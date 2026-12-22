import XCTest
@testable import KeyLensCore

final class KeyboardExampleTests: XCTestCase {
    func testBundledExamplesOnlyPressEnabledSampleKeys() throws {
        for preset in try LayoutPresetStore.loadBundled().values {
            let example = KeyboardExample(preset: preset, keymap: VialKeymap.fromPreset(preset), layer: 0)
            XCTAssertEqual(example.keys.map(\.keyID), preset.keys.map(\.id))
            XCTAssertFalse(example.sequence.isEmpty)
            for id in example.sequence {
                let pressed = example.presentations(pressed: id).filter(\.isPressed)
                XCTAssertEqual(pressed.map(\.keyID), [id])
                XCTAssertFalse(try XCTUnwrap(pressed.first).isDisabled)
            }
            XCTAssertEqual(example.presentations(pressed: nil), example.keys)
        }
    }

    func testCornixManualLayerAndHoldSource() throws {
        let preset = try LayoutPresetStore.loadBundled(.cornixLP42)
        let keymap = try XCTUnwrap(VialKeymap.fromPreset(preset))
        let base = KeyboardExample(preset: preset, keymap: keymap, layer: 0)
        let layer = KeyboardExample(preset: preset, keymap: keymap, layer: 1)
        XCTAssertNotEqual(base.keys, layer.keys)
        let hold = base.presentations(pressed: base.sequence.last)
        XCTAssertTrue(hold.contains { $0.isLayerActiveSource && $0.layerTarget != nil })
    }
}
