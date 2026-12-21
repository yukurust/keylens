import XCTest
@testable import KeyLensCore

final class VialTests: XCTestCase {
    func testVilParserReadsMultiLayerMatrixExport() throws {
        let layer0: [[String]] = [
            ["KC_TAB", "KC_Q", "KC_W"],
            ["KC_ESC", "KC_A", "KC_S"]
        ]
        let layer1: [[String]] = [
            ["KC_TRNS", "KC_1", "KC_2"],
            ["KC_NO", "KC_TRNS", "KC_MINUS"]
        ]
        let json: [String: Any] = [
            "version": 1,
            "uid": 1234,
            "layout": [layer0, layer1],
            "vial_protocol": 6,
            "via_protocol": 9
        ]
        let data = try JSONSerialization.data(withJSONObject: json)
        let keymap = try VialKeymapParser.parse(data: data, sourceDescription: "fixture.vil")
        XCTAssertEqual(keymap.layerCount, 2)
        XCTAssertEqual(keymap.rows, 2)
        XCTAssertEqual(keymap.cols, 3)
        XCTAssertEqual(keymap.sourceDescription, "fixture.vil")
        XCTAssertEqual(keymap.rawKeycode(layer: 0, row: 0, col: 0), "KC_TAB")
        XCTAssertEqual(keymap.rawKeycode(layer: 1, row: 0, col: 0), "KC_TRNS")
        XCTAssertEqual(keymap.rawKeycode(layer: 1, row: 1, col: 2), "KC_MINUS")
        XCTAssertNil(keymap.rawKeycode(layer: 2, row: 0, col: 0))
        XCTAssertNil(keymap.rawKeycode(layer: 0, row: 9, col: 0))
    }

    func testVilParserSupportsVialStyleLayerArraysAndNumericKeycodes() throws {
        // Vial GUI exports layer arrays with numeric/string keycodes in real files.
        let layer0: [[Any]] = [
            [0x0004, 0x5221, "KC_TAB"], // KC_A, MO(1), KC_TAB
            ["KC_TRNS", 0x0000, 0x4105] // TRNS, NO, LT(1, KC_B)
        ]
        let layer1: [[Any]] = [
            [0x001E, "KC_1", "LT2(KC_SPACE)"],
            ["LCTL_T(KC_TAB)", "KC_EQUAL", "KC_NUHS"]
        ]
        let json: [String: Any] = ["version": 1, "layout": [layer0, layer1]]
        let data = try JSONSerialization.data(withJSONObject: json)
        let keymap = try VialKeymapParser.parse(data: data)
        XCTAssertEqual(keymap.rawKeycode(layer: 0, row: 0, col: 0), "KC_A")
        XCTAssertEqual(keymap.rawKeycode(layer: 0, row: 0, col: 1), "MO(1)")
        XCTAssertEqual(keymap.rawKeycode(layer: 0, row: 1, col: 0), "KC_TRNS")
        XCTAssertEqual(keymap.rawKeycode(layer: 0, row: 1, col: 1), "KC_NO")
        XCTAssertEqual(keymap.rawKeycode(layer: 0, row: 1, col: 2), "LT(1, KC_B)")
        XCTAssertEqual(keymap.rawKeycode(layer: 1, row: 0, col: 0), "KC_1")
        XCTAssertEqual(keymap.rawKeycode(layer: 1, row: 0, col: 2), "LT2(KC_SPACE)")
        XCTAssertEqual(keymap.rawKeycode(layer: 1, row: 1, col: 0), "LCTL_T(KC_TAB)")
        XCTAssertEqual(keymap.rawKeycode(layer: 1, row: 1, col: 1), "KC_EQUAL")
        XCTAssertEqual(keymap.rawKeycode(layer: 1, row: 1, col: 2), "KC_NUHS")
    }

    func testVilParserSupportsSingleLayer2DAndFlatWithMatrixHint() throws {
        let single2D: [String: Any] = [
            "layout": [
                ["KC_A", "KC_B"],
                ["KC_C", "KC_D"]
            ]
        ]
        let keymap1 = try VialKeymapParser.parse(data: JSONSerialization.data(withJSONObject: single2D))
        XCTAssertEqual(keymap1.layerCount, 1)
        XCTAssertEqual(keymap1.rows, 2)
        XCTAssertEqual(keymap1.cols, 2)
        XCTAssertEqual(keymap1.rawKeycode(layer: 0, row: 1, col: 0), "KC_C")

        let flat: [String: Any] = [
            "matrix": ["rows": 2, "cols": 2],
            "layout": [["KC_A", "KC_B", "KC_C", "KC_D"]]
        ]
        let keymap2 = try VialKeymapParser.parse(data: JSONSerialization.data(withJSONObject: flat))
        XCTAssertEqual(keymap2.rows, 2)
        XCTAssertEqual(keymap2.cols, 2)
        XCTAssertEqual(keymap2.rawKeycode(layer: 0, row: 1, col: 1), "KC_D")

        let explicitLayers: [String: Any] = [
            "layer_names": ["Base", "Fn"],
            "layers": [
                [["KC_A", "KC_B"]],
                [["KC_1", "KC_2"]]
            ]
        ]
        let keymap3 = try VialKeymapParser.parse(data: JSONSerialization.data(withJSONObject: explicitLayers))
        XCTAssertEqual(keymap3.layerNames, ["Base", "Fn"])
        XCTAssertEqual(keymap3.rawKeycode(layer: 1, row: 0, col: 1), "KC_2")
    }

    func testVilParserErrors() {
        XCTAssertThrowsError(try VialKeymapParser.parse(data: Data("{ broken".utf8))) { error in
            guard case VialParseError.invalidJSON = error else {
                return XCTFail("expected invalidJSON, got \(error)")
            }
        }
        XCTAssertThrowsError(try VialKeymapParser.parse(jsonString: "{}")) { error in
            XCTAssertEqual(error as? VialParseError, .missingLayout)
        }
        XCTAssertThrowsError(try VialKeymapParser.parse(jsonString: #"{"layout":[]}"#))
        let ragged = #"{"layout":[[["KC_A","KC_B"],["KC_C"]]]}"#
        XCTAssertThrowsError(try VialKeymapParser.parse(jsonString: ragged))
    }

    func testKCTransparentFallsBackThroughLowerLayers() throws {
        let layer0 = [
            ["KC_Q", "KC_W", "KC_NO", "KC_E"],
            ["KC_A", "KC_B", "KC_C", "KC_D"]
        ]
        let layer1 = [
            ["KC_TRNS", "KC_1", "KC_TRNS", "KC_6"],
            ["KC_TRNS", "KC_TRNS", "KC_TRNS", "KC_TRNS"]
        ]
        let layer2 = [
            ["KC_Z", "KC_TRNS", "KC_TRNS", "KC_7"],
            ["KC_Y", "KC_G", "KC_H", "KC_J"]
        ]
        let keymap = try VialKeymap(layers: [layer0, layer1, layer2])
        let resolver = VialLayerResolver(keymap: keymap)

        // Basic fallback to layer 0.
        XCTAssertEqual(resolver.keycode(at: MatrixPosition(row: 0, col: 0), layer: 1), "KC_Q")
        // Layer 2 overrides layer 0.
        XCTAssertEqual(resolver.keycode(at: MatrixPosition(row: 0, col: 0), layer: 2), "KC_Z")
        // Layer 2 transparent falls back to layer 1 KC_1 (not straight to layer 0).
        XCTAssertEqual(resolver.keycode(at: MatrixPosition(row: 0, col: 1), layer: 2), "KC_1")
        // Layer 2 transparent at col 2 falls through layer1 (also transparent) to layer0 KC_NO.
        XCTAssertEqual(resolver.keycode(at: MatrixPosition(row: 0, col: 2), layer: 2), "KC_NO")
        // KC_NO in layer0 is not treated as transparent even when upper layers are transparent.
        XCTAssertEqual(resolver.keycode(at: MatrixPosition(row: 0, col: 2), layer: 1), "KC_NO")
        // All-transparent column returns KC_TRNS sentinel.
        XCTAssertEqual(resolver.keycode(at: MatrixPosition(row: 1, col: 0), layer: 1), "KC_A")
        let allTransparent = [
            ["KC_TRNS", "KC_TRNS"],
            ["KC_TRNS", "KC_TRNS"]
        ]
        let transparentMap = try VialKeymap(layers: [allTransparent])
        XCTAssertEqual(
            VialLayerResolver(keymap: transparentMap).keycode(at: MatrixPosition(row: 0, col: 0), layer: 0),
            "KC_TRNS"
        )
        // Out-of-range layer indices clamp to available layers.
        XCTAssertEqual(resolver.keycode(at: MatrixPosition(row: 0, col: 0), layer: 99), "KC_Z")
        XCTAssertEqual(resolver.keycode(at: MatrixPosition(row: 0, col: 0), layer: -3), "KC_Q")
    }

    func testModTapHasNoBadgeButLayerHoldKeysDo() {
        // MO(n): no tap character, but a layer badge.
        let mo = QMKKeycodeInterpreter.presentation(for: "MO(1)", shifted: false)
        XCTAssertEqual(mo.mainLabel, "MO")
        XCTAssertEqual(mo.sublabel, "L1")
        XCTAssertEqual(mo.layerTarget, 1)
        XCTAssertTrue(mo.isHoldLayer)

        // LT(n, kc): tap label + layer badge.
        let lt = QMKKeycodeInterpreter.presentation(for: "LT(2, KC_SPACE)", shifted: false)
        XCTAssertEqual(lt.mainLabel, "Space")
        XCTAssertEqual(lt.sublabel, "L2")
        XCTAssertEqual(lt.layerTarget, 2)
        XCTAssertTrue(lt.isHoldLayer)

        // Vial export shorthand LT1(KC_TAB).
        let ltVial = QMKKeycodeInterpreter.presentation(for: "LT1(KC_TAB)", shifted: false)
        XCTAssertEqual(ltVial.mainLabel, "Tab")
        XCTAssertEqual(ltVial.sublabel, "L1")
        XCTAssertEqual(ltVial.layerTarget, 1)
        XCTAssertTrue(ltVial.isHoldLayer)

        // Shifted tap label on a layer-tap key follows JIS Shift.
        let ltShifted = QMKKeycodeInterpreter.presentation(for: "LT(1, KC_2)", shifted: true)
        XCTAssertEqual(ltShifted.mainLabel, "\"")
        XCTAssertEqual(ltShifted.sublabel, "L1")

        // Mod-Tap (hold = modifier only): NO layer badge.
        let lctlTap = QMKKeycodeInterpreter.presentation(for: "LCTL_T(KC_TAB)", shifted: false)
        XCTAssertEqual(lctlTap.mainLabel, "Tab")
        XCTAssertNil(lctlTap.sublabel)
        XCTAssertNil(lctlTap.layerTarget)
        XCTAssertFalse(lctlTap.isHoldLayer)

        let mtTap = QMKKeycodeInterpreter.presentation(for: "MT(MOD_LCTL, KC_TAB)", shifted: false)
        XCTAssertEqual(mtTap.mainLabel, "Tab")
        XCTAssertNil(mtTap.sublabel)
        XCTAssertFalse(mtTap.isHoldLayer)

        let shiftTap = QMKKeycodeInterpreter.presentation(for: "LSFT_T(KC_A)", shifted: false)
        XCTAssertEqual(shiftTap.mainLabel, "A")
        XCTAssertNil(shiftTap.sublabel)
        XCTAssertFalse(shiftTap.isHoldLayer)

        // Plain keys have neither badge nor hold behavior.
        let plain = QMKKeycodeInterpreter.presentation(for: "KC_Q", shifted: false)
        XCTAssertEqual(plain.mainLabel, "Q")
        XCTAssertNil(plain.sublabel)
        XCTAssertFalse(plain.isHoldLayer)

        // S(kc) wrapper applies Shift to the label.
        let shifted = QMKKeycodeInterpreter.presentation(for: "S(KC_2)", shifted: false)
        XCTAssertEqual(shifted.mainLabel, "\"")
        XCTAssertNil(shifted.sublabel)
        XCTAssertTrue(shifted.explicitShift)

        // Toggle layer functions are not hold-layer keys.
        let tg = QMKKeycodeInterpreter.presentation(for: "TG(2)", shifted: false)
        XCTAssertEqual(tg.mainLabel, "L2")
        XCTAssertNil(tg.sublabel)
        XCTAssertFalse(tg.isHoldLayer)
    }

    func testActiveLayerResolutionFromHeldMOAndLTKeys() throws {
        let cornix = try LayoutPresetStore.loadBundled(.cornixLP42)
        let keymap = try XCTUnwrap(VialKeymap.fromPreset(cornix))
        let resolver = VialLayerResolver(keymap: keymap)
        let lt1 = MatrixPosition(row: 7, col: 5) // RT0 LT(1, KC_SPC)
        let lt2 = MatrixPosition(row: 7, col: 3) // RT2 LT(2, KC_ENT)
        XCTAssertEqual(resolver.activeLayer(heldPositions: []), 0)
        XCTAssertEqual(resolver.activeLayer(heldPositions: [lt1]), 1)
        XCTAssertEqual(resolver.activeLayer(heldPositions: [lt2]), 2)
        XCTAssertEqual(resolver.activeLayer(heldPositions: [lt1, lt2]), 2)
        // The real keymap stores KC_NO on the activated layer at the LT key cell,
        // so the hold source is still recovered from the lower layer.
        let sources1 = resolver.layerHoldSourcePositions(heldPositions: [lt1], activeLayer: 1)
        XCTAssertEqual(sources1, [lt1])
        let sources2 = resolver.layerHoldSourcePositions(heldPositions: [lt1, lt2], activeLayer: 2)
        XCTAssertEqual(sources2, [lt1, lt2])
        // A regular key held alongside LT(1) is not a layer source.
        let regular = MatrixPosition(row: 0, col: 1) // L01 Q
        XCTAssertEqual(resolver.layerHoldSourcePositions(heldPositions: [lt1, regular], activeLayer: 1), [lt1])

        func presentation(keyID: String, layer: Int, shifted: Bool = false) throws -> QMKKeyPresentation {
            let key = try XCTUnwrap(cornix.key(id: keyID))
            return resolver.qmkPresentation(for: key, activeLayer: layer, shifted: shifted)
        }
        // Base layer.
        XCTAssertEqual(try presentation(keyID: "L00", layer: 0).mainLabel, "Esc")
        XCTAssertEqual(try presentation(keyID: "L01", layer: 0).mainLabel, "Q")
        XCTAssertEqual(try presentation(keyID: "L30", layer: 0).mainLabel, "⌃")
        XCTAssertEqual(try presentation(keyID: "L31", layer: 0).mainLabel, "⌘")
        XCTAssertEqual(try presentation(keyID: "L32", layer: 0).mainLabel, "⌥")
        XCTAssertEqual(try presentation(keyID: "R70", layer: 0).mainLabel, "→")
        XCTAssertEqual(try presentation(keyID: "R71", layer: 0).mainLabel, "↓")
        XCTAssertEqual(try presentation(keyID: "R72", layer: 0).mainLabel, "←")
        XCTAssertEqual(try presentation(keyID: "RT0", layer: 0).mainLabel, "Space")
        XCTAssertEqual(try presentation(keyID: "RT0", layer: 0).sublabel, "L1")
        XCTAssertEqual(try presentation(keyID: "RT2", layer: 0).mainLabel, "Return")
        XCTAssertEqual(try presentation(keyID: "RT2", layer: 0).sublabel, "L2")
        // Layer 1 (arrows), reached by holding LT(1, KC_SPC).
        XCTAssertEqual(try presentation(keyID: "R10", layer: 1).mainLabel, "←")
        XCTAssertEqual(try presentation(keyID: "R11", layer: 1).mainLabel, "↓")
        XCTAssertEqual(try presentation(keyID: "R12", layer: 1).mainLabel, "↑")
        XCTAssertEqual(try presentation(keyID: "R13", layer: 1).mainLabel, "→")
        XCTAssertTrue(try presentation(keyID: "L00", layer: 1).isDisabled) // KC_NO
        // Layer 2 (symbols), reached by holding LT(2, KC_ENT).
        XCTAssertEqual(try presentation(keyID: "L01", layer: 2).mainLabel, "!")
        XCTAssertEqual(try presentation(keyID: "R02", layer: 2).mainLabel, "7")
        XCTAssertEqual(try presentation(keyID: "R10", layer: 2).mainLabel, "@")
        XCTAssertEqual(try presentation(keyID: "R10", layer: 2, shifted: true).mainLabel, "`")
    }

    func testActiveLayerIteratesThroughNestedLayerKeys() throws {
        let layer0 = [
            ["KC_Q", "MO(1)"],
            ["KC_A", "KC_B"]
        ]
        let layer1 = [
            ["MO(2)", "KC_TRNS"],
            ["KC_TRNS", "KC_TRNS"]
        ]
        let layer2 = [
            ["KC_X", "KC_Y"],
            ["KC_Z", "KC_W"]
        ]
        let keymap = try VialKeymap(layers: [layer0, layer1, layer2])
        let resolver = VialLayerResolver(keymap: keymap)
        let mo1 = MatrixPosition(row: 0, col: 1)
        let mo2OnLayer1 = MatrixPosition(row: 0, col: 0)
        XCTAssertEqual(resolver.activeLayer(heldPositions: [mo1]), 1)
        // While MO(1) is held, [0,0] resolves to MO(2) on layer 1.
        XCTAssertEqual(resolver.activeLayer(heldPositions: [mo1, mo2OnLayer1]), 2)
        // Pressing [0,0] alone does not activate layer 1 first, so it remains Q/base.
        XCTAssertEqual(resolver.activeLayer(heldPositions: [mo2OnLayer1]), 0)
    }

    func testVialRawKeycodeDecoding() {
        XCTAssertEqual(VialKeycodeDecoder.decode(0x0000), "KC_NO")
        XCTAssertEqual(VialKeycodeDecoder.decode(0x0001), "KC_TRNS")
        XCTAssertEqual(VialKeycodeDecoder.decode(0x0004), "KC_A")
        XCTAssertEqual(VialKeycodeDecoder.decode(0x001D), "KC_Z")
        XCTAssertEqual(VialKeycodeDecoder.decode(0x001E), "KC_1")
        XCTAssertEqual(VialKeycodeDecoder.decode(0x0027), "KC_0")
        XCTAssertEqual(VialKeycodeDecoder.decode(0x0028), "KC_ENT")
        XCTAssertEqual(VialKeycodeDecoder.decode(0x002C), "KC_SPC")
        XCTAssertEqual(VialKeycodeDecoder.decode(0x003A), "KC_F1")
        XCTAssertEqual(VialKeycodeDecoder.decode(0x0045), "KC_F12")
        XCTAssertEqual(VialKeycodeDecoder.decode(0x5221), "MO(1)")
        XCTAssertEqual(VialKeycodeDecoder.decode(0x5222), "MO(2)")
        XCTAssertEqual(VialKeycodeDecoder.decode(0x4105), "LT(1, KC_B)")
        XCTAssertEqual(VialKeycodeDecoder.decode(0x422B), "LT(2, KC_TAB)")
        XCTAssertEqual(VialKeycodeDecoder.decode(0x2105), "LCTL_T(KC_B)")
        XCTAssertEqual(VialKeycodeDecoder.decode(0x00E1), "KC_LSFT")
        XCTAssertEqual(VialKeycodeDecoder.decode(0x0087), "KC_INT1")
        // Decoded LT/MO strings feed back into the interpreter.
        let lt = QMKKeycodeInterpreter.presentation(for: VialKeycodeDecoder.decode(0x4105), shifted: false)
        XCTAssertEqual(lt.mainLabel, "B")
        XCTAssertEqual(lt.sublabel, "L1")
        let mo = QMKKeycodeInterpreter.presentation(for: VialKeycodeDecoder.decode(0x5221), shifted: false)
        XCTAssertEqual(mo.sublabel, "L1")
    }

    func testMatrixPollResponseDecoding() {
        // 8 rows x 7 cols -> 1 byte per row, 2 header bytes + 8 bytes = 10 bytes.
        var report = [UInt8](repeating: 0, count: 10)
        report[0] = 0x02
        report[1] = 0x03
        report[2 + 3] = 1 << 3 // row 3 col 3
        report[2 + 7] = 1 << 5 // row 7 col 5
        report[2 + 0] = 1 << 0 | 1 << 6 // row 0 col 0 and col 6
        let pressed = VialProtocol.decodeMatrixState(report: report, rows: 8, cols: 7)
        XCTAssertEqual(pressed, [
            MatrixPosition(row: 3, col: 3),
            MatrixPosition(row: 7, col: 5),
            MatrixPosition(row: 0, col: 0),
            MatrixPosition(row: 0, col: 6)
        ])
        XCTAssertTrue(VialProtocol.decodeMatrixState(report: [0x02, 0x03], rows: 8, cols: 7).isEmpty)

        // 2 rows x 9 cols -> 2 bytes per row, LSB-first little-endian bit packing
        // with the last byte holding the lowest-numbered columns.
        var wide = [UInt8](repeating: 0, count: 2 + 2 * 2)
        wide[0] = 0x02
        wide[1] = 0x03
        // row 0: col 8 -> rowData[0] bit 0; col 0 -> rowData[1] bit 0; col 7 -> rowData[1] bit 7.
        wide[2] = 1 << 0
        wide[3] = 1 << 0 | 1 << 7
        let widePressed = VialProtocol.decodeMatrixState(report: wide, rows: 2, cols: 9)
        XCTAssertEqual(widePressed, [
            MatrixPosition(row: 0, col: 8),
            MatrixPosition(row: 0, col: 0),
            MatrixPosition(row: 0, col: 7)
        ])
        XCTAssertEqual(VialProtocol.matrixPollResponseLength(rows: 8, cols: 7), 10)
        XCTAssertEqual(VialProtocol.matrixPollResponseLength(rows: 2, cols: 9), 6)
    }

    func testVialProtocolRequestsAndKeymapBufferDecoding() throws {
        let poll = VialProtocol.matrixPollRequest()
        XCTAssertEqual(poll.count, 32)
        XCTAssertEqual(Array(poll.prefix(2)), [0x02, 0x03])
        XCTAssertEqual(Array(VialProtocol.getLayerCountRequest().prefix(1)), [0x11])
        let getBuffer = VialProtocol.keymapGetBufferRequest(offset: 0x0102, size: 28)
        XCTAssertEqual(Array(getBuffer.prefix(4)), [0x12, 0x01, 0x02, 28])
        XCTAssertEqual(VialProtocol.decodeLayerCount(report: [0x11, 3]), 3)
        XCTAssertNil(VialProtocol.decodeLayerCount(report: [0x10, 3]))
        XCTAssertNil(VialProtocol.decodeLayerCount(report: [0x11, 0]))

        let chunk: [UInt8] = [0x12, 0x00, 0x00, 0x04, 0x00, 0x04, 0x52, 0x21] + [UInt8](repeating: 0, count: 24)
        XCTAssertEqual(VialProtocol.decodeKeymapChunk(report: chunk, requestedSize: 4), [0x00, 0x04, 0x52, 0x21])
        XCTAssertNil(VialProtocol.decodeKeymapChunk(report: chunk, requestedSize: 2))

        // 2 layers x 2 rows x 2 cols, big-endian keycodes.
        var buffer: [UInt8] = []
        let values: [UInt16] = [
            0x0004, 0x0005, 0x5221, 0x001E, // layer 0: A, B, MO(1), 1
            0x0001, 0x0001, 0x0001, 0x0001  // layer 1: TRNS x4
        ]
        for value in values {
            buffer.append(UInt8((value >> 8) & 0xFF))
            buffer.append(UInt8(value & 0xFF))
        }
        let matrices = try XCTUnwrap(VialProtocol.decodeKeymap(layers: 2, rows: 2, cols: 2, data: buffer))
        XCTAssertEqual(matrices.count, 2)
        XCTAssertEqual(matrices[0][0][0], "KC_A")
        XCTAssertEqual(matrices[0][0][1], "KC_B")
        XCTAssertEqual(matrices[0][1][0], "MO(1)")
        XCTAssertEqual(matrices[0][1][1], "KC_1")
        XCTAssertEqual(matrices[1][0][0], "KC_TRNS")
        XCTAssertNil(VialProtocol.decodeKeymap(layers: 2, rows: 2, cols: 2, data: Array(buffer.prefix(4))))
    }

    func testVialUnlockStatusRequestDecodingAndResponseMatching() {
        let request = VialProtocol.vialUnlockStatusRequest()
        XCTAssertEqual(request.count, 32)
        XCTAssertEqual(Array(request.prefix(2)), [0xFE, 0x05])

        let unlockedBytes: [UInt8] = [0x01, 0x00, 0x01, 0x01, 0x01, 0x02]
            + [UInt8](repeating: 0xFF, count: 26)
        let unlocked = VialProtocol.decodeUnlockStatus(report: unlockedBytes)
        XCTAssertEqual(unlocked?.unlocked, true)
        XCTAssertEqual(unlocked?.inProgress, false)
        XCTAssertEqual(unlocked?.combo, [
            MatrixPosition(row: 1, col: 1),
            MatrixPosition(row: 1, col: 2)
        ])
        XCTAssertEqual(unlocked?.comboText, "A + S")

        let lockedBytes: [UInt8] = [0x00, 0x00, 0x01, 0x01, 0x01, 0x02]
            + [UInt8](repeating: 0xFF, count: 26)
        let locked = VialProtocol.decodeUnlockStatus(report: lockedBytes)
        XCTAssertEqual(locked?.unlocked, false)
        XCTAssertEqual(locked?.comboText, "A + S")

        let customCombo = VialProtocol.decodeUnlockStatus(
            report: [0x00, 0x01, 0x02, 0x03, 0x01, 0x04, 0xFF, 0xFF]
        )
        XCTAssertEqual(customCombo?.unlocked, false)
        XCTAssertEqual(customCombo?.inProgress, true)
        XCTAssertEqual(customCombo?.comboText, "row 2 col 3 + row 1 col 4")
        XCTAssertNil(VialProtocol.decodeUnlockStatus(report: [0x02, 0x03]))
        XCTAssertNil(VialProtocol.decodeUnlockStatus(report: [0x00]))

        // Matching requires the expected header/value id/offset/length.
        XCTAssertTrue(VialProtocol.matchesResponse(unlockedBytes, expectation: .unlockStatus))
        XCTAssertFalse(VialProtocol.matchesResponse(unlockedBytes, expectation: .layerCount))
        let layerCountResponse: [UInt8] = [0x11, 0x0A] + [UInt8](repeating: 0, count: 30)
        XCTAssertTrue(VialProtocol.matchesResponse(layerCountResponse, expectation: .layerCount))
        XCTAssertFalse(VialProtocol.matchesResponse(unlockedBytes, expectation: .layerCount))

        let chunk: [UInt8] = [0x12, 0x01, 0x02, 0x04, 0x00, 0x04, 0x52, 0x21]
            + [UInt8](repeating: 0, count: 24)
        XCTAssertTrue(VialProtocol.matchesResponse(chunk, expectation: .keymapChunk(offset: 0x0102)))
        XCTAssertFalse(VialProtocol.matchesResponse(chunk, expectation: .keymapChunk(offset: 0x0103)))
        let truncatedChunk: [UInt8] = [0x12, 0x00, 0x00, 0x1C, 0x00, 0x04, 0x52, 0x21]
        XCTAssertFalse(VialProtocol.matchesResponse(truncatedChunk, expectation: .keymapChunk(offset: 0)))

        let matrixReport: [UInt8] = [0x02, 0x03] + [UInt8](repeating: 0, count: 8)
        XCTAssertTrue(VialProtocol.matchesResponse(matrixReport, expectation: .matrix(rows: 8, cols: 7)))
        XCTAssertFalse(VialProtocol.matchesResponse(matrixReport, expectation: .matrix(rows: 9, cols: 7)))
        XCTAssertFalse(VialProtocol.matchesResponse(unlockedBytes, expectation: .matrix(rows: 8, cols: 7)))

        XCTAssertEqual(
            VialProtocol.decodeKeymapChunk(report: chunk, requestedSize: 4, expectedOffset: 0x0102),
            [0x00, 0x04, 0x52, 0x21]
        )
        XCTAssertNil(
            VialProtocol.decodeKeymapChunk(report: chunk, requestedSize: 4, expectedOffset: 0x0100)
        )

        // Non-matrix reports must never be interpreted as pressed cells, even if
        // they are long enough to cover the matrix bitfields.
        XCTAssertTrue(VialProtocol.decodeMatrixState(report: unlockedBytes, rows: 8, cols: 7).isEmpty)
        XCTAssertTrue(VialProtocol.decodeMatrixState(report: layerCountResponse, rows: 8, cols: 7).isEmpty)
        XCTAssertTrue(VialProtocol.decodeMatrixState(report: truncatedChunk, rows: 8, cols: 7).isEmpty)
    }
}

extension VialTests {
    func testOSLTTTGTOAndDFKeycodesDecodeAndInterpretAsLayerOperations() {
        // Vial/QMK layer operation encodings.
        XCTAssertEqual(VialKeycodeDecoder.decode(0x5221), "MO(1)")
        XCTAssertEqual(VialKeycodeDecoder.decode(0x5242), "DF(2)")
        XCTAssertEqual(VialKeycodeDecoder.decode(0x5261), "TG(1)")
        XCTAssertEqual(VialKeycodeDecoder.decode(0x5281), "OSL(1)")
        XCTAssertEqual(VialKeycodeDecoder.decode(0x5202), "TO(2)")
        XCTAssertEqual(VialKeycodeDecoder.decode(0x52C1), "TT(1)")

        // OSL and TT act as layers while held (and are highlighted as layer sources).
        let osl = QMKKeycodeInterpreter.presentation(for: "OSL(1)", shifted: false)
        XCTAssertEqual(osl.mainLabel, "OSL")
        XCTAssertEqual(osl.sublabel, "L1")
        XCTAssertEqual(osl.layerTarget, 1)
        XCTAssertTrue(osl.isHoldLayer)

        let tt = QMKKeycodeInterpreter.presentation(for: "TT(2)", shifted: false)
        XCTAssertEqual(tt.mainLabel, "TT")
        XCTAssertEqual(tt.sublabel, "L2")
        XCTAssertEqual(tt.layerTarget, 2)
        XCTAssertTrue(tt.isHoldLayer)

        // TG/TO/DF are layer operations but not hold-layer keys; TG keeps its
        // existing "L<n>" label with no badge (mod-tap style).
        let tg = QMKKeycodeInterpreter.presentation(for: "TG(2)", shifted: false)
        XCTAssertEqual(tg.mainLabel, "L2")
        XCTAssertNil(tg.sublabel)
        XCTAssertFalse(tg.isHoldLayer)
        XCTAssertEqual(tg.layerTarget, 2)

        let to = QMKKeycodeInterpreter.parse("TO(3)")
        XCTAssertEqual(to.kind, .to(layer: 3))
        XCTAssertEqual(to.layerTarget, 3)
        XCTAssertFalse(to.isHoldLayer)

        let df = QMKKeycodeInterpreter.parse("DF(2)")
        XCTAssertEqual(df.kind, .defaultLayer(layer: 2))
        XCTAssertEqual(df.layerTarget, 2)
        XCTAssertFalse(df.isHoldLayer)

        let parsedTT = QMKKeycodeInterpreter.parse("TT(1)")
        XCTAssertEqual(parsedTT.kind, .layerTapToggle(layer: 1))
        let parsedOSL = QMKKeycodeInterpreter.parse("OSL(1)")
        XCTAssertEqual(parsedOSL.kind, .oneShot(layer: 1))
    }

    func testActiveLayerIncludesOSLTTAndLatchedLayersWithHighestPriority() throws {
        let layer0 = [
            ["KC_A", "KC_B", "OSL(1)", "TT(2)"],
            ["MO(3)", "KC_C", "KC_D", "KC_E"]
        ]
        let layer1 = [
            ["KC_1", "KC_2", "KC_TRNS", "KC_TRNS"],
            ["KC_TRNS", "KC_TRNS", "KC_TRNS", "KC_TRNS"]
        ]
        let layer2 = [
            ["KC_4", "KC_5", "KC_TRNS", "KC_TRNS"],
            ["KC_TRNS", "KC_TRNS", "KC_TRNS", "KC_TRNS"]
        ]
        let layer3 = [
            ["KC_7", "KC_8", "KC_TRNS", "KC_TRNS"],
            ["KC_TRNS", "KC_TRNS", "KC_TRNS", "KC_TRNS"]
        ]
        let keymap = try VialKeymap(layers: [layer0, layer1, layer2, layer3])
        let resolver = VialLayerResolver(keymap: keymap)
        let osl = MatrixPosition(row: 0, col: 2)
        let tt = MatrixPosition(row: 0, col: 3)
        let mo = MatrixPosition(row: 1, col: 0)

        XCTAssertEqual(resolver.activeLayer(heldPositions: [osl]), 1)
        XCTAssertEqual(resolver.activeLayer(heldPositions: [tt]), 2)
        XCTAssertEqual(resolver.activeLayer(heldPositions: [osl, tt]), 2)
        XCTAssertEqual(resolver.activeLayer(heldPositions: [osl, tt, mo]), 3)
        XCTAssertEqual(
            resolver.layerHoldSourcePositions(heldPositions: [osl, tt], activeLayer: 2),
            [osl, tt]
        )
        // Toggled/persisted layers participate in priority and key resolution.
        XCTAssertEqual(resolver.activeLayer(heldPositions: [], additionalLayers: [1]), 1)
        XCTAssertEqual(resolver.activeLayer(heldPositions: [mo], additionalLayers: [1]), 3)
        XCTAssertEqual(resolver.activeLayer(heldPositions: [osl], additionalLayers: [2]), 2)
        // Releasing every layer key returns to base.
        XCTAssertEqual(resolver.activeLayer(heldPositions: []), 0)
    }

    func testStatefulLayerActionsToggleSwitchDefaultOneShotAndTapToggle() throws {
        let layer0 = [["KC_A", "KC_B"], ["KC_C", "KC_D"]]
        let layer1 = [["KC_1", "KC_2"], ["KC_3", "KC_4"]]
        let layer2 = [["KC_5", "KC_6"], ["KC_7", "KC_8"]]
        let keymap = try VialKeymap(layers: [layer0, layer1, layer2])
        let resolver = VialLayerResolver(keymap: keymap)

        var state = CornixLayerState(
            monitoringEnabled: true,
            rawHIDConnected: true,
            layerCount: 3
        )
        XCTAssertEqual(state.effectiveLayer(resolver: resolver).index, 0)

        // TG(1): latch on press, release keeps layer 1, second press releases it.
        state.handleLayerKeyDown(id: "tg1", code: "TG(1)")
        state.handleLayerKeyUp(id: "tg1")
        XCTAssertEqual(state.effectiveLayer(resolver: resolver).index, 1)
        state.handleLayerKeyDown(id: "tg1", code: "TG(1)")
        state.handleLayerKeyUp(id: "tg1")
        XCTAssertEqual(state.effectiveLayer(resolver: resolver).index, 0)

        // TO(2) switches exclusively; another TO(1) replaces it.
        state.handleLayerKeyDown(id: "to2", code: "TO(2)")
        state.handleLayerKeyUp(id: "to2")
        XCTAssertEqual(state.effectiveLayer(resolver: resolver).index, 2)
        state.handleLayerKeyDown(id: "to1", code: "TO(1)")
        state.handleLayerKeyUp(id: "to1")
        XCTAssertEqual(state.effectiveLayer(resolver: resolver).index, 1)

        // DF(2) changes the default layer until another DF(0).
        state.handleLayerKeyDown(id: "df2", code: "DF(2)")
        state.handleLayerKeyUp(id: "df2")
        XCTAssertEqual(state.effectiveLayer(resolver: resolver).index, 2)
        state.handleLayerKeyDown(id: "df0", code: "DF(0)")
        state.handleLayerKeyUp(id: "df0")
        XCTAssertEqual(state.latchedLayers, [1])
        XCTAssertEqual(state.effectiveLayer(resolver: resolver).index, 1)

        state.resetLayerOperations()
        XCTAssertEqual(state.effectiveLayer(resolver: resolver).index, 0)

        // OSL(2): released without another key -> one-shot layer stays active
        // until the next key press, which consumes it.
        state.handleLayerKeyDown(id: "osl2", code: "OSL(2)")
        XCTAssertEqual(state.oneShotLayers, [])
        state.handleLayerKeyUp(id: "osl2")
        XCTAssertEqual(state.oneShotLayers, [2])
        XCTAssertEqual(state.effectiveLayer(resolver: resolver).index, 2)
        state.handleLayerKeyDown(id: "char", code: "KC_A")
        XCTAssertEqual(state.oneShotLayers, [2], "one-shot layer stays active while the next key is held")
        XCTAssertEqual(state.effectiveLayer(resolver: resolver).index, 2)
        state.handleLayerKeyUp(id: "char")
        XCTAssertEqual(state.oneShotLayers, [])
        XCTAssertEqual(state.effectiveLayer(resolver: resolver).index, 0)

        // TT(1): a clean tap toggles layer 1, while pressing another key while
        // held interrupts the tap latch.
        state.handleLayerKeyDown(id: "tt1", code: "TT(1)")
        state.handleLayerKeyUp(id: "tt1")
        XCTAssertEqual(state.latchedLayers, [1])
        XCTAssertEqual(state.effectiveLayer(resolver: resolver).index, 1)
        state.handleLayerKeyDown(id: "tt1", code: "TT(1)")
        state.handleLayerKeyDown(id: "char", code: "KC_A")
        state.handleLayerKeyUp(id: "tt1")
        XCTAssertEqual(state.latchedLayers, [1], "interrupted TT must not toggle")
        state.handleLayerKeyDown(id: "tt1", code: "TT(1)")
        state.handleLayerKeyUp(id: "tt1")
        XCTAssertEqual(state.latchedLayers, [])

        // Disconnect/monitoring-off clears persistent layer state.
        state.handleLayerKeyDown(id: "tg2", code: "TG(2)")
        state.handleLayerKeyUp(id: "tg2")
        XCTAssertEqual(state.effectiveLayer(resolver: resolver).index, 2)
        state.setRawHIDConnected(false)
        XCTAssertTrue(state.latchedLayers.isEmpty)
        XCTAssertTrue(state.oneShotLayers.isEmpty)
        XCTAssertEqual(state.defaultLayerIndex, 0)
    }

    func testVialDefinitionProtocolRequestsDecodersAndXZRoundTrip() throws {
        let idReq = VialProtocol.vialGetKeyboardIDRequest()
        XCTAssertEqual(idReq.count, 32)
        XCTAssertEqual(Array(idReq.prefix(2)), [0xFE, 0x00])

        let sizeReq = VialProtocol.vialGetSizeRequest()
        XCTAssertEqual(sizeReq.count, 32)
        XCTAssertEqual(Array(sizeReq.prefix(2)), [0xFE, 0x01])

        let pageReq = VialProtocol.vialGetDefinitionRequest(page: 0x0102)
        XCTAssertEqual(pageReq.count, 32)
        XCTAssertEqual(Array(pageReq.prefix(6)), [0xFE, 0x02, 0x02, 0x01, 0x00, 0x00])

        let optReq = VialProtocol.layoutOptionsRequest()
        XCTAssertEqual(optReq.count, 32)
        XCTAssertEqual(Array(optReq.prefix(2)), [0x02, 0x02])

        let idReply: [UInt8] = [0x06, 0x00, 0x00, 0x00, 0xB9, 0xBC, 0x09, 0xB2, 0x9D, 0x37, 0x4C, 0xEA]
            + [UInt8](repeating: 0, count: 20)
        XCTAssertTrue(VialProtocol.matchesResponse(idReply, expectation: .vialKeyboardID))
        let identity = try XCTUnwrap(VialProtocol.decodeKeyboardID(report: idReply))
        XCTAssertEqual(identity.vialProtocol, 6)

        // 752 = 0x02F0 in little-endian.
        let sizeReply: [UInt8] = [0xF0, 0x02, 0x00, 0x00] + [UInt8](repeating: 0, count: 28)
        XCTAssertTrue(VialProtocol.matchesResponse(sizeReply, expectation: .vialDefinitionSize))
        XCTAssertEqual(VialProtocol.decodeVialDefinitionSize(report: sizeReply), 752)
        // Unlock status bytes [0x01, 0x00, ..., 0xFF...] must not match definition size.
        let unlockReply: [UInt8] = [0x01, 0x00, 0x01, 0x01, 0x01, 0x02] + [UInt8](repeating: 0xFF, count: 26)
        XCTAssertFalse(VialProtocol.matchesResponse(unlockReply, expectation: .vialDefinitionSize))

        // Page 0 requires the XZ magic header; page > 0 filters concurrent unlock/matrix noise.
        let xzPage0 = VialProtocol.xzMagic + [UInt8](repeating: 0x11, count: 26)
        XCTAssertTrue(VialProtocol.matchesResponse(xzPage0, expectation: .vialDefinitionBlock(page: 0, expectedLength: 32)))
        XCTAssertFalse(VialProtocol.matchesResponse(unlockReply, expectation: .vialDefinitionBlock(page: 0, expectedLength: 32)))
        XCTAssertFalse(VialProtocol.matchesResponse(unlockReply, expectation: .vialDefinitionBlock(page: 1, expectedLength: 32)))
        let matrixNoise: [UInt8] = [0x02, 0x03] + [UInt8](repeating: 0, count: 30)
        XCTAssertFalse(VialProtocol.matchesResponse(matrixNoise, expectation: .vialDefinitionBlock(page: 1, expectedLength: 32)))

        let optReply: [UInt8] = [0x02, 0x02, 0x00, 0x00, 0x00, 0x05] + [UInt8](repeating: 0, count: 26)
        XCTAssertTrue(VialProtocol.matchesResponse(optReply, expectation: .layoutOptions))
        XCTAssertEqual(VialProtocol.decodeLayoutOptions(report: optReply), 5)

        // Real XZ compress/decompress roundtrip via Foundation `.lzma`.
        let sample = Data(#"{"name":"Test","matrix":{"rows":2,"cols":2},"layouts":{"keymap":[["0,0","0,1"]]}}"#.utf8)
        let compressed = try (sample as NSData).compressed(using: .lzma) as Data
        XCTAssertTrue(Array(compressed.prefix(6)) == VialProtocol.xzMagic)
        let decompressed = try VialProtocol.decompressVialDefinition(compressed)
        XCTAssertEqual(decompressed, sample)
    }

    func testVialDefinitionParserParsesCornixV112KLEAndConvertsGlobalRotation() throws {
        // Real Cornix LP V1.12 firmware vial.json KLE payload (8x7 matrix, 48 keys +
        // 2 encoder press switches 2,6/5,6 + 4 encoder rotation markers "e").
        let cornixV112JSON = """
        {
          "name": "HID Keyboard",
          "vendorId": "0xE118",
          "productId": "0x0001",
          "lighting": "none",
          "matrix": { "rows": 8, "cols": 7 },
          "layouts": {
            "labels": [["Firmware Version", "V1.12"]],
            "keymap": [
              [{"x":3},"0,3",{"x":6.5},"4,3"],
              [{"y":-0.75,"x":2},"0,2",{"x":1},"0,4"],
              [{"y":-0.95,"x":9.5},"4,4"],
              [{"y":-0.97,"x":11.5},"4,2"],
              [{"y":-0.83},"0,0\\n\\n\\n\\n1","0,1",{"x":3},"0,5",{"x":2.5},"4,5",{"x":3},"4,1","4,0"],
              [{"y":-0.5,"x":3},"1,3",{"x":6.5},"5,3"],
              [{"y":-0.75,"x":2},"1,2",{"x":1},"1,4"],
              [{"y":-0.95,"x":9.5},"5,4"],
              [{"y":-0.97,"x":11.5},"5,2"],
              [{"y":-0.8300000000000001},"1,0","1,1",{"x":3},"1,5",{"x":2.5},"5,5",{"x":3},"5,1","5,0"],
              [{"y":-0.5,"x":3},"2,3",{"x":2},"2,6",{"x":0.5},"5,6",{"x":2},"6,3"],
              [{"y":-0.75,"x":2},"2,2",{"x":1},"2,4"],
              [{"y":-0.9500000000000002,"x":9.5},"6,4"],
              [{"y":-0.9699999999999998,"x":11.5},"6,2"],
              [{"y":-0.95,"x":15.25},"0,0\\n\\n\\n\\n\\n\\n\\n\\n\\ne","0,1\\n\\n\\n\\n\\n\\n\\n\\n\\ne",{"x":0.5},"1,0\\n\\n\\n\\n\\n\\n\\n\\n\\ne","1,1\\n\\n\\n\\n\\n\\n\\n\\n\\ne"],
              [{"y":-0.8300000000000001},"2,0","2,1",{"x":3},"2,5",{"x":2.5},"6,5",{"x":3},"6,1","6,0"],
              [{"y":-0.25,"x":2},"3,2"],
              [{"y":-0.9199999999999999,"x":11.5},"7,2"],
              [{"y":-0.8300000000000001},"3,0","3,1",{"x":10.5},"7,1","7,0"],
              [{"y":-0.9199999999999999,"x":3.5},"3,3",{"x":5.5},"7,3"],
              [{"r":11.93,"rx":5,"ry":4.75,"y":-1.0499999999999998,"x":-0.5},"3,4"],
              [{"r":23,"y":-1.0499999999999998,"x":0.5},"3,5"],
              [{"r":-23,"y":0.7300000000000004,"x":2.6400000000000006},"7,5"],
              [{"r":-11.93,"rx":9.25,"y":-1,"x":-0.25},"7,4"]
            ]
          }
        }
        """
        let compressed = try (Data(cornixV112JSON.utf8) as NSData).compressed(using: .lzma) as Data
        let definition = try VialDefinitionParser.parseCompressedXZ(compressed)
        XCTAssertEqual(definition.rows, 8)
        XCTAssertEqual(definition.cols, 7)
        XCTAssertEqual(definition.vendorID, 0xE118)
        XCTAssertEqual(definition.productID, 0x0001)
        XCTAssertEqual(definition.encoderCount, 2)
        // Single-choice ["Firmware Version", "V1.12"] uses 0 VIA_LAYOUT_OPTIONS bits.
        XCTAssertEqual(definition.layoutOptionBitCount, 0)
        // 48 normal keys + 2 encoder press switches (2,6 and 5,6); 4 encoder "e" items excluded.
        XCTAssertEqual(definition.activeKeys().count, 50)

        let bundled = try LayoutPresetStore.loadBundled(.cornixLP42)
        let preset = definition.toLayoutPreset(basePreset: bundled, deviceName: "Cornix")
        try LayoutPresetStore.validate(preset)
        XCTAssertEqual(preset.keys.count, 50)
        XCTAssertTrue(preset.name.contains("Cornix"))
        XCTAssertNotNil(preset.key(id: "M2_6"))
        XCTAssertNotNil(preset.key(id: "M5_6"))

        // Verify exact KLE global-pivot rotation -> centered local-pivot KeyDefinition conversion.
        let lt0 = try XCTUnwrap(preset.key(id: "LT0"))
        let lt1 = try XCTUnwrap(preset.key(id: "LT1"))
        let lt2 = try XCTUnwrap(preset.key(id: "LT2"))
        let rt0 = try XCTUnwrap(preset.key(id: "RT0"))
        let rt1 = try XCTUnwrap(preset.key(id: "RT1"))
        let rt2 = try XCTUnwrap(preset.key(id: "RT2"))
        XCTAssertEqual(lt0.x, 3.5, accuracy: 0.001)
        XCTAssertEqual(lt0.y, 3.63, accuracy: 0.001)
        XCTAssertEqual(lt0.r, 0, accuracy: 0.001)
        XCTAssertEqual(lt1.r, 11.93, accuracy: 0.001)
        XCTAssertEqual(lt1.center.x, 5.1137, accuracy: 0.001)
        XCTAssertEqual(lt1.center.y, 4.2119, accuracy: 0.001)
        XCTAssertEqual(lt2.r, 23.0, accuracy: 0.001)
        XCTAssertEqual(lt2.center.x, 6.1549, accuracy: 0.001)
        XCTAssertEqual(lt2.center.y, 4.5884, accuracy: 0.001)
        XCTAssertEqual(rt0.r, -23.0, accuracy: 0.001)
        XCTAssertEqual(rt0.center.x, 8.3319, accuracy: 0.001)
        XCTAssertEqual(rt0.center.y, 4.5633, accuracy: 0.001)
        XCTAssertEqual(rt1.r, -11.93, accuracy: 0.001)
        XCTAssertEqual(rt1.center.x, 9.3912, accuracy: 0.001)
        XCTAssertEqual(rt1.center.y, 4.2091, accuracy: 0.001)
        XCTAssertEqual(rt2.x, 10.0, accuracy: 0.001)
        XCTAssertEqual(rt2.y, 3.63, accuracy: 0.001)
    }

    func testVialDefinitionParserSupportsLayoutOptionsDecalsAndReverseLEnter() throws {
        let json = """
        {
          "name": "OptionBoard",
          "matrix": { "rows": 2, "cols": 4 },
          "layouts": {
            "labels": [
              "Split Backspace",
              ["Bottom Row", "ANSI", "ISO", "Tsangan"]
            ],
            "keymap": [
              [
                {"d": true}, "Decal",
                {"w": 2}, "0,0\\n\\n\\n0,0",
                {"x": -2}, "0,0\\n\\n\\n0,1", "0,1\\n\\n\\n0,1",
                {"x2": -0.25, "w": 1.25, "h": 2, "w2": 1.5, "h2": 1}, "0,2"
              ],
              [
                "1,0\\n\\n\\n1,0",
                {"x": -1, "w": 1.5}, "1,0\\n\\n\\n1,2"
              ]
            ]
          }
        }
        """
        let baseDef = try VialDefinitionParser.parse(data: Data(json.utf8))
        // 1 bit for boolean + 2 bits for 3-choice select = 3 bits total.
        XCTAssertEqual(baseDef.layoutOptionBitCount, 3)

        // Default mask 0 -> Split Backspace=0 (2u key 0,0), Bottom Row=0 (1u key 1,0).
        let defaultPreset = baseDef.toLayoutPreset()
        XCTAssertEqual(defaultPreset.keys.count, 3) // 0,0 + 0,2 + 1,0 (decal skipped)
        XCTAssertEqual(defaultPreset.keys.first { $0.matrix == MatrixPosition(row: 0, col: 0) }?.w, 2.0)
        XCTAssertEqual(defaultPreset.keys.first { $0.matrix == MatrixPosition(row: 0, col: 2) }?.shape, .jisEnter)

        // Mask binary 1_10 = 6 -> Split Backspace=1 (two 1u keys 0,0 & 0,1), Bottom Row=2 (1.5u key 1,0).
        let altDef = baseDef.withLayoutOptionsMask(0b110)
        XCTAssertEqual(altDef.unpackLayoutOptions(0b110), [1, 2])
        let altPreset = altDef.toLayoutPreset()
        XCTAssertEqual(altPreset.keys.count, 4)
        XCTAssertEqual(altPreset.keys.first { $0.matrix == MatrixPosition(row: 0, col: 0) }?.w, 1.0)
        XCTAssertNotNil(altPreset.keys.first { $0.matrix == MatrixPosition(row: 0, col: 1) })
        XCTAssertEqual(altPreset.keys.first { $0.matrix == MatrixPosition(row: 1, col: 0) }?.w, 1.5)
    }
}
