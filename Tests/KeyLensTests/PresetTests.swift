import CoreGraphics
import SwiftUI
import XCTest
@testable import KeyLensCore

final class PresetTests: XCTestCase {
    private var presets: [LayoutPresetID: KeyLayoutPreset] = [:]

    override func setUpWithError() throws {
        presets = try LayoutPresetStore.loadBundled()
    }

    func testBothBundledPresetsLoad() throws {
        XCTAssertEqual(Set(presets.keys), Set(LayoutPresetID.bundledCases))
        let magic = try XCTUnwrap(presets[.magicKeyboardJIS])
        let cornix = try XCTUnwrap(presets[.cornixLP42])
        XCTAssertEqual(magic.presetId, .magicKeyboardJIS)
        XCTAssertEqual(cornix.presetId, .cornixLP42)
        XCTAssertEqual(magic.schemaVersion, 1)
        XCTAssertEqual(cornix.schemaVersion, 1)
    }

    func testMagicKeyboardJISHasAllRequiredPhysicalKeys() throws {
        let magic = try XCTUnwrap(presets[.magicKeyboardJIS])
        XCTAssertEqual(magic.keys.count, 81)
        XCTAssertEqual(Set(magic.keys.map(\.id)).count, 81)

        var expected: [String] = ["esc"]
        expected.append(contentsOf: (1...12).map { "f\($0)" })
        expected.append("touch_id")
        expected.append(contentsOf: ["1", "2", "3", "4", "5", "6", "7", "8", "9", "0"])
        expected.append(contentsOf: ["minus", "caret", "yen", "delete"])
        expected.append(contentsOf: ["tab", "q", "w", "e", "r", "t", "y", "u", "i", "o", "p", "at", "lbracket"])
        expected.append("return")
        expected.append(contentsOf: ["caps", "a", "s", "d", "f", "g", "h", "j", "k", "l", "semicolon", "colon", "rbracket"])
        expected.append(contentsOf: ["lshift", "z", "x", "c", "v", "b", "n", "m", "comma", "period", "slash", "ro", "rshift"])
        expected.append(contentsOf: ["fn", "lctrl", "lopt", "lcmd", "eisuu", "space", "kana", "rcmd", "ropt", "left", "up", "down", "right"])
        XCTAssertEqual(expected.count, 81)
        XCTAssertEqual(Set(magic.keys.map(\.id)), Set(expected))
        for id in expected {
            XCTAssertNotNil(magic.key(id: id), "missing key \(id)")
        }
    }

    func testMagicKeyboardJISPhysicalGeometry() throws {
        let magic = try XCTUnwrap(presets[.magicKeyboardJIS])
        func key(_ id: String) throws -> KeyDefinition {
            try XCTUnwrap(magic.key(id: id), "missing \(id)")
        }

        // Overall 14.5u x 6.0u MacBook-style layout.
        let geometry = LayoutGeometry(keys: magic.keys)
        let bounds = geometry.contentBoundsUnits()
        XCTAssertEqual(bounds.width, 14.5, accuracy: 0.0001)
        XCTAssertEqual(bounds.height, 6.0, accuracy: 0.0001)

        // Top row: Esc 1.5u + F1..F12 + Touch ID.
        let esc = try key("esc")
        XCTAssertEqual(esc.x, 0, accuracy: 0.0001)
        XCTAssertEqual(esc.w, 1.5, accuracy: 0.0001)
        for index in 1...12 {
            let fKey = try key("f\(index)")
            XCTAssertEqual(fKey.x, 1.5 + Double(index - 1), accuracy: 0.0001)
            XCTAssertEqual(fKey.w, 1.0, accuracy: 0.0001)
            XCTAssertEqual(fKey.y, 0, accuracy: 0.0001)
        }
        let touchID = try key("touch_id")
        XCTAssertEqual(touchID.x, 13.5, accuracy: 0.0001)
        XCTAssertEqual(touchID.w, 1.0, accuracy: 0.0001)

        // Number row JIS: 1 (1.5u), 2..0, -, ^, ¥, Delete.
        let one = try key("1")
        XCTAssertEqual(one.x, 0)
        XCTAssertEqual(one.w, 1.5)
        let zero = try key("0")
        XCTAssertEqual(zero.x, 9.5, accuracy: 0.0001)
        XCTAssertEqual(try key("minus").x, 10.5, accuracy: 0.0001)
        XCTAssertEqual(try key("caret").x, 11.5, accuracy: 0.0001)
        XCTAssertEqual(try key("yen").x, 12.5, accuracy: 0.0001)
        XCTAssertEqual(try key("delete").x, 13.5, accuracy: 0.0001)

        // JIS Return is one closed reverse-L shape spanning Q + home rows.
        let returnKey = try key("return")
        XCTAssertEqual(returnKey.shape, .jisEnter)
        XCTAssertEqual(returnKey.x, 13.0, accuracy: 0.0001)
        XCTAssertEqual(returnKey.y, 2.0, accuracy: 0.0001)
        XCTAssertEqual(returnKey.w, 1.5, accuracy: 0.0001)
        XCTAssertEqual(returnKey.h, 2.0, accuracy: 0.0001)
        let enterPath = JISEnterShape().path(in: CGRect(x: 0, y: 0, width: 1.5, height: 2.0))
        XCTAssertFalse(enterPath.isEmpty)
        XCTAssertEqual(enterPath.boundingRect.width, 1.5, accuracy: 0.001)
        XCTAssertEqual(enterPath.boundingRect.height, 2.0, accuracy: 0.001)
        // The reverse-L outline visits the top arm and lower arm corners (single closed subpath).
        let pathBounds = enterPath.boundingRect
        XCTAssertEqual(pathBounds.minX, 0, accuracy: 0.001)
        XCTAssertEqual(pathBounds.minY, 0, accuracy: 0.001)

        // Q row and home row punctuation under the Return overhang.
        XCTAssertEqual(try key("at").x, 11.0, accuracy: 0.0001)
        XCTAssertEqual(try key("lbracket").x, 12.0, accuracy: 0.0001)
        XCTAssertEqual(try key("semicolon").x, 10.25, accuracy: 0.0001)
        XCTAssertEqual(try key("colon").x, 11.25, accuracy: 0.0001)
        XCTAssertEqual(try key("rbracket").x, 12.25, accuracy: 0.0001)

        // Z row: 1.75u shifts and the ろ/_ key immediately left of right Shift.
        XCTAssertEqual(try key("lshift").w, 1.75, accuracy: 0.0001)
        XCTAssertEqual(try key("ro").x, 11.75, accuracy: 0.0001)
        XCTAssertEqual(try key("rshift").x, 12.75, accuracy: 0.0001)
        XCTAssertEqual(try key("rshift").w, 1.75, accuracy: 0.0001)

        // Bottom row modifiers, spacebar, and reverse-T arrows.
        let bottomIDs = ["fn", "lctrl", "lopt", "lcmd", "eisuu", "space", "kana", "rcmd", "ropt", "left", "up", "down", "right"]
        XCTAssertEqual(bottomIDs.count, 13)
        for id in bottomIDs {
            XCTAssertEqual(try key(id).y >= 5.0, true, "\(id) must be in bottom row")
        }
        let space = try key("space")
        XCTAssertEqual(space.w, 3.0, accuracy: 0.0001)
        let up = try key("up")
        let down = try key("down")
        let left = try key("left")
        let right = try key("right")
        XCTAssertEqual(up.h, 0.5, accuracy: 0.0001)
        XCTAssertEqual(down.h, 0.5, accuracy: 0.0001)
        XCTAssertEqual(up.x, down.x, accuracy: 0.0001)
        XCTAssertEqual(up.y, 5.0, accuracy: 0.0001)
        XCTAssertEqual(down.y, 5.5, accuracy: 0.0001)
        XCTAssertEqual(left.y, 5.0, accuracy: 0.0001)
        XCTAssertEqual(left.h, 1.0, accuracy: 0.0001)
        XCTAssertEqual(right.y, 5.0, accuracy: 0.0001)
        XCTAssertEqual(right.h, 1.0, accuracy: 0.0001)
        XCTAssertEqual(left.x + left.w, up.x, accuracy: 0.0001)
        XCTAssertEqual(down.x + down.w, right.x, accuracy: 0.0001)
        XCTAssertEqual(up.x, 12.5, accuracy: 0.0001)
        XCTAssertEqual(up.w, 1.0, accuracy: 0.0001)
        XCTAssertEqual(left.x, 11.5, accuracy: 0.0001)
        XCTAssertEqual(right.x, 13.5, accuracy: 0.0001)

        // All 81 keys have complete schema fields in the JSON document.
        let url = try XCTUnwrap(presetURL(id: "magic_keyboard_jis"))
        let raw = try Data(contentsOf: url)
        let object = try XCTUnwrap(JSONSerialization.jsonObject(with: raw) as? [String: Any])
        let rawKeys = try XCTUnwrap(object["keys"] as? [[String: Any]])
        XCTAssertEqual(rawKeys.count, 81)
        for rawKey in rawKeys {
            for field in ["id", "matrix", "x", "y", "w", "h", "r", "rx", "ry", "shape", "defaultCode"] {
                XCTAssertNotNil(rawKey[field], "missing field \(field) in \(rawKey["id"] ?? "?")")
            }
        }
    }

    func testCornixLP48Has48KeysAndSplitStructure() throws {
        let cornix = try XCTUnwrap(presets[.cornixLP42])
        XCTAssertEqual(cornix.presetId, .cornixLP42)
        XCTAssertEqual(cornix.presetId.rawValue, "cornix_lp_48")
        XCTAssertTrue(cornix.name.contains("48"))
        XCTAssertEqual(cornix.keys.count, 48)
        XCTAssertEqual(Set(cornix.keys.map(\.id)).count, 48)
        XCTAssertEqual(Set(cornix.keys.compactMap(\.matrix)).count, 48)

        // 4 rows x 6 columns per hand: matrix rows 0...3 and 4...7, cols 0...5.
        let expectedMatrices = Set(
            (0..<8).flatMap { row in (0..<6).map { MatrixPosition(row: row, col: $0) } }
        )
        XCTAssertEqual(Set(cornix.keys.compactMap(\.matrix)), expectedMatrices)
        XCTAssertEqual(cornix.matrixDimensions?.rows, 8)
        XCTAssertEqual(cornix.matrixDimensions?.cols, 7)
        XCTAssertTrue(
            cornix.keys.allSatisfy { $0.matrix?.col != 6 },
            "matrix column 6 is reserved for the rotary encoders, not physical keys"
        )

        // Every hand has 4 x 6 = 24 keys, including the three extra bottom-row keys.
        let leftKeys = cornix.keys.filter { ($0.matrix?.row ?? -1) < 4 }
        let rightKeys = cornix.keys.filter { ($0.matrix?.row ?? -1) >= 4 }
        XCTAssertEqual(leftKeys.count, 24)
        XCTAssertEqual(rightKeys.count, 24)

        let bottomLeft = [MatrixPosition(row: 3, col: 0), MatrixPosition(row: 3, col: 1), MatrixPosition(row: 3, col: 2)]
        let bottomRight = [MatrixPosition(row: 7, col: 0), MatrixPosition(row: 7, col: 1), MatrixPosition(row: 7, col: 2)]
        for matrix in bottomLeft + bottomRight {
            XCTAssertTrue(cornix.keys.contains { $0.matrix == matrix }, "missing key at \(matrix)")
        }
        XCTAssertEqual(cornix.key(id: "L30")?.matrix, MatrixPosition(row: 3, col: 0))
        XCTAssertEqual(cornix.key(id: "L31")?.matrix, MatrixPosition(row: 3, col: 1))
        XCTAssertEqual(cornix.key(id: "L32")?.matrix, MatrixPosition(row: 3, col: 2))
        XCTAssertEqual(cornix.key(id: "R70")?.matrix, MatrixPosition(row: 7, col: 0))
        XCTAssertEqual(cornix.key(id: "R71")?.matrix, MatrixPosition(row: 7, col: 1))
        XCTAssertEqual(cornix.key(id: "R72")?.matrix, MatrixPosition(row: 7, col: 2))

        XCTAssertEqual(cornix.key(id: "LT0")?.matrix, MatrixPosition(row: 3, col: 3))
        XCTAssertEqual(cornix.key(id: "LT1")?.matrix, MatrixPosition(row: 3, col: 4))
        XCTAssertEqual(cornix.key(id: "LT2")?.matrix, MatrixPosition(row: 3, col: 5))
        XCTAssertEqual(cornix.key(id: "RT0")?.matrix, MatrixPosition(row: 7, col: 5))
        XCTAssertEqual(cornix.key(id: "RT1")?.matrix, MatrixPosition(row: 7, col: 4))
        XCTAssertEqual(cornix.key(id: "RT2")?.matrix, MatrixPosition(row: 7, col: 3))
    }

    func testCornixLP48ColumnStaggerBottomRowAndThumbGeometry() throws {
        let cornix = try XCTUnwrap(presets[.cornixLP42])
        // Official Jezail Funder plate CAD (Cornix-Plate 1.2mm.dxf, 19.05mm = 1u):
        // cols 0, 1, 5 sit 0.25u (4.76mm) below col 3; cols 2, 4 sit 0.125u (2.38mm) below.
        let stagger = [0.25, 0.25, 0.125, 0.0, 0.125, 0.25]
        let mirrorTopLeftX = 14.2656
        for row in 0..<3 {
            for col in 0..<6 {
                let leftKey = try XCTUnwrap(cornix.key(id: "L\(row)\(col)"))
                XCTAssertEqual(leftKey.x, Double(col), accuracy: 0.0001)
                XCTAssertEqual(leftKey.y, stagger[col] + Double(row), accuracy: 0.0001)
                XCTAssertEqual(leftKey.w, 1.0, accuracy: 0.0001)
                XCTAssertEqual(leftKey.h, 1.0, accuracy: 0.0001)
                XCTAssertEqual(leftKey.r, 0)

                let rightKey = try XCTUnwrap(
                    cornix.keys.first { $0.matrix == MatrixPosition(row: 4 + row, col: col) }
                )
                XCTAssertEqual(rightKey.x, mirrorTopLeftX - Double(col), accuracy: 0.0001)
                XCTAssertEqual(rightKey.y, stagger[col] + Double(row), accuracy: 0.0001)
                XCTAssertEqual(rightKey.w, 1.0, accuracy: 0.0001)
                XCTAssertEqual(rightKey.h, 1.0, accuracy: 0.0001)
                XCTAssertEqual(rightKey.r, 0)
            }
        }
        // Distinct column offsets prove the columns are staggered, not a uniform grid.
        let leftColumnTops = Set((0..<6).map { col in cornix.key(id: "L0\(col)")!.y })
        XCTAssertEqual(leftColumnTops.count, 3)
        XCTAssertEqual(leftColumnTops.max()! - leftColumnTops.min()!, 0.25, accuracy: 0.0001)

        // Bottom row has six keys per hand: three staggered outer keys and three
        // thumb-cluster keys forming the 99.5mm-radius CAD arc (0° / ±11.93° / ±23.87°).
        XCTAssertEqual(cornix.key(id: "L30")?.x ?? -1, 0.0, accuracy: 0.0001)
        XCTAssertEqual(cornix.key(id: "L30")?.y ?? -1, 3.25, accuracy: 0.0001)
        XCTAssertEqual(cornix.key(id: "L31")?.x ?? -1, 1.0, accuracy: 0.0001)
        XCTAssertEqual(cornix.key(id: "L31")?.y ?? -1, 3.25, accuracy: 0.0001)
        XCTAssertEqual(cornix.key(id: "L32")?.x ?? -1, 2.0, accuracy: 0.0001)
        XCTAssertEqual(cornix.key(id: "L32")?.y ?? -1, 3.125, accuracy: 0.0001)
        XCTAssertEqual(cornix.key(id: "R70")?.x ?? -1, mirrorTopLeftX, accuracy: 0.0001)
        XCTAssertEqual(cornix.key(id: "R70")?.y ?? -1, 3.25, accuracy: 0.0001)
        XCTAssertEqual(cornix.key(id: "R71")?.x ?? -1, mirrorTopLeftX - 1.0, accuracy: 0.0001)
        XCTAssertEqual(cornix.key(id: "R71")?.y ?? -1, 3.25, accuracy: 0.0001)
        XCTAssertEqual(cornix.key(id: "R72")?.x ?? -1, mirrorTopLeftX - 2.0, accuracy: 0.0001)
        XCTAssertEqual(cornix.key(id: "R72")?.y ?? -1, 3.125, accuracy: 0.0001)

        let lt0 = try XCTUnwrap(cornix.key(id: "LT0"))
        let lt1 = try XCTUnwrap(cornix.key(id: "LT1"))
        let lt2 = try XCTUnwrap(cornix.key(id: "LT2"))
        let rt0 = try XCTUnwrap(cornix.key(id: "RT0"))
        let rt1 = try XCTUnwrap(cornix.key(id: "RT1"))
        let rt2 = try XCTUnwrap(cornix.key(id: "RT2"))
        XCTAssertEqual(lt0.x, 3.6575, accuracy: 0.0001)
        XCTAssertEqual(lt0.y, 3.3550, accuracy: 0.0001)
        XCTAssertEqual(lt0.r, 0, accuracy: 0.0001)
        XCTAssertEqual(rt2.x, 10.6081, accuracy: 0.0001)
        XCTAssertEqual(rt2.y, 3.3550, accuracy: 0.0001)
        XCTAssertEqual(rt2.r, 0, accuracy: 0.0001)
        XCTAssertEqual(lt1.r, 11.93, accuracy: 0.0001)
        XCTAssertEqual(lt2.r, 23.87, accuracy: 0.0001)
        XCTAssertEqual(rt1.r, -11.93, accuracy: 0.0001)
        XCTAssertEqual(rt0.r, -23.87, accuracy: 0.0001)
        for key in [lt1, lt2, rt0, rt1] {
            XCTAssertEqual(key.rx, 0.5, accuracy: 0.0001)
            XCTAssertEqual(key.ry, 0.5, accuracy: 0.0001)
        }

        // Thumb cluster centers follow the physical CAD arc downward and inward
        // with uniform ~1.099u (20.93mm) center-to-center spacing.
        let lt0Center = finalCenter(of: lt0)
        let lt1Center = finalCenter(of: lt1)
        let lt2Center = finalCenter(of: lt2)
        let rt1Center = finalCenter(of: rt1)
        let rt0Center = finalCenter(of: rt0)
        XCTAssertEqual(lt0Center.x, 4.1575, accuracy: 0.0001)
        XCTAssertEqual(lt0Center.y, 3.8550, accuracy: 0.0001)
        XCTAssertEqual(lt1Center.x, 5.2501, accuracy: 0.0001)
        XCTAssertEqual(lt1Center.y, 3.9693, accuracy: 0.0001)
        XCTAssertEqual(lt2Center.x, 6.2952, accuracy: 0.0001)
        XCTAssertEqual(lt2Center.y, 4.3099, accuracy: 0.0001)
        XCTAssertEqual(rt1Center.x, 10.0155, accuracy: 0.0001)
        XCTAssertEqual(rt1Center.y, 3.9693, accuracy: 0.0001)
        XCTAssertEqual(rt0Center.x, 8.9704, accuracy: 0.0001)
        XCTAssertEqual(rt0Center.y, 4.3099, accuracy: 0.0001)

        // Monotonic downward arc: LT2 drops noticeably (~0.455u) below LT0.
        XCTAssertLessThan(lt0Center.y, lt1Center.y)
        XCTAssertLessThan(lt1Center.y, lt2Center.y)
        XCTAssertGreaterThan(lt2Center.y - lt0Center.y, 0.45)
        let d01 = hypot(lt1Center.x - lt0Center.x, lt1Center.y - lt0Center.y)
        let d12 = hypot(lt2Center.x - lt1Center.x, lt2Center.y - lt1Center.y)
        XCTAssertEqual(d01, 1.0986, accuracy: 0.002)
        XCTAssertEqual(d12, 1.0992, accuracy: 0.002)
        XCTAssertEqual(d01, d12, accuracy: 0.002)

        // No two keycaps (0.91u) or cells (1.0u) overlap anywhere on the 48-key layout.
        let keycapSide = Double(1.0 - 2.0 * LayoutGeometry.keyInsetRatio)
        for i in 0..<cornix.keys.count {
            for j in (i + 1)..<cornix.keys.count {
                let a = cornix.keys[i]
                let b = cornix.keys[j]
                let cellGap = orientedSquareGap(a, b, side: 1.0)
                XCTAssertGreaterThanOrEqual(cellGap, -0.0001, "1u cells overlap: \(a.id) vs \(b.id)")
                let capGap = orientedSquareGap(a, b, side: keycapSide)
                XCTAssertGreaterThan(capGap, 0.08, "keycaps too close/overlapping: \(a.id) vs \(b.id)")
            }
        }

        // The two hands are exact mirror images across x = 7.6328 (sum = 15.2656).
        for row in 0..<4 {
            for col in 0..<6 {
                let left = try XCTUnwrap(cornix.keys.first { $0.matrix == MatrixPosition(row: row, col: col) })
                let right = try XCTUnwrap(cornix.keys.first { $0.matrix == MatrixPosition(row: row + 4, col: col) })
                let lc = finalCenter(of: left)
                let rc = finalCenter(of: right)
                XCTAssertEqual(lc.x + rc.x, 15.2656, accuracy: 0.0001, "mirror x for \(left.id)/\(right.id)")
                XCTAssertEqual(lc.y, rc.y, accuracy: 0.0001, "mirror y for \(left.id)/\(right.id)")
                XCTAssertEqual(right.r, -left.r, accuracy: 0.0001, "mirror rotation for \(left.id)/\(right.id)")
            }
        }

        // Bounds/canvas are derived from the 15.2656u-wide, CAD-accurate layout.
        let geometry = LayoutGeometry(keys: cornix.keys)
        let bounds = geometry.contentBoundsUnits()
        XCTAssertEqual(bounds.minX, 0.0, accuracy: 0.0001)
        XCTAssertEqual(bounds.minY, 0.0, accuracy: 0.0001)
        XCTAssertEqual(bounds.maxX, 15.2656, accuracy: 0.0001)
        XCTAssertEqual(bounds.width, 15.2656, accuracy: 0.0001)
        XCTAssertEqual(bounds.height, 4.969464, accuracy: 0.0001)
        let canvas = geometry.canvasSizePoints()
        XCTAssertEqual(canvas.width, 745, accuracy: 0.001)
        XCTAssertEqual(canvas.height, 251, accuracy: 0.001)
        let originOffset = geometry.keyOriginOffsetUnits()
        XCTAssertEqual(originOffset.x, LayoutGeometry.canvasPaddingUnits - bounds.minX, accuracy: 0.0001)
        XCTAssertEqual(originOffset.y, LayoutGeometry.canvasPaddingUnits - bounds.minY, accuracy: 0.0001)
    }

    private func orientedSquareGap(_ a: KeyDefinition, _ b: KeyDefinition, side: Double) -> Double {
        func corners(_ key: KeyDefinition) -> [CGPoint] {
            let center = finalCenter(of: key)
            let radians = key.r * .pi / 180.0
            let c = cos(radians)
            let s = sin(radians)
            let h = side / 2.0
            return [(-h, -h), (h, -h), (h, h), (-h, h)].map { dx, dy in
                CGPoint(x: Double(center.x) + dx * c - dy * s, y: Double(center.y) + dx * s + dy * c)
            }
        }
        let p1 = corners(a)
        let p2 = corners(b)
        var axes: [CGPoint] = []
        for pts in [p1, p2] {
            for idx in 0..<2 {
                let dx = pts[idx + 1].x - pts[idx].x
                let dy = pts[idx + 1].y - pts[idx].y
                let length = hypot(dx, dy)
                axes.append(CGPoint(x: -dy / length, y: dx / length))
            }
        }
        var maxSeparation = -Double.greatestFiniteMagnitude
        for axis in axes {
            let proj1 = p1.map { Double($0.x * axis.x + $0.y * axis.y) }
            let proj2 = p2.map { Double($0.x * axis.x + $0.y * axis.y) }
            let sep = max((proj2.min() ?? 0) - (proj1.max() ?? 0), (proj1.min() ?? 0) - (proj2.max() ?? 0))
            if sep > maxSeparation { maxSeparation = sep }
        }
        return maxSeparation
    }

    func testCornixPresetIncludesComplete10LayerVialKeymapAndResolution() throws {
        let cornix = try XCTUnwrap(presets[.cornixLP42])
        let layers = try XCTUnwrap(cornix.layers)
        XCTAssertEqual(layers.count, 10)
        XCTAssertEqual(layers.map(\.name), ["Base", "Layer 1", "Layer 2", "Layer 3", "Layer 4", "Layer 5", "Layer 6", "Layer 7", "Layer 8", "Layer 9"])
        for layer in layers {
            XCTAssertEqual(Set(layer.keys.keys), Set(cornix.keys.map(\.id)), "layer \(layer.name) must define all 48 keys")
        }
        for key in cornix.keys {
            XCTAssertEqual(layers[0].keys[key.id], key.defaultCode, "base layer/defaultCode mismatch for \(key.id)")
        }
        // The six added bottom-row keys carry the real device fallback codes.
        XCTAssertEqual(cornix.key(id: "L30")?.defaultCode, "KC_LCTL")
        XCTAssertEqual(cornix.key(id: "L31")?.defaultCode, "KC_LGUI")
        XCTAssertEqual(cornix.key(id: "L32")?.defaultCode, "KC_LALT")
        XCTAssertEqual(cornix.key(id: "R70")?.defaultCode, "KC_RGHT")
        XCTAssertEqual(cornix.key(id: "R71")?.defaultCode, "KC_DOWN")
        XCTAssertEqual(cornix.key(id: "R72")?.defaultCode, "KC_LEFT")
        XCTAssertEqual(cornix.key(id: "LT0")?.defaultCode, "KC_LSFT")
        XCTAssertEqual(cornix.key(id: "LT1")?.defaultCode, "KC_LALT")
        XCTAssertEqual(cornix.key(id: "RT0")?.defaultCode, "LT(1, KC_SPC)")
        XCTAssertEqual(cornix.key(id: "RT2")?.defaultCode, "LT(2, KC_ENT)")

        let keymap = try XCTUnwrap(VialKeymap.fromPreset(cornix))
        XCTAssertEqual(keymap.layerCount, 10)
        XCTAssertEqual(keymap.rows, 8)
        XCTAssertEqual(keymap.cols, 7)
        XCTAssertEqual(keymap.layerNames, layers.map(\.name))
        XCTAssertEqual(keymap.rawKeycode(layer: 0, position: MatrixPosition(row: 3, col: 0)), "KC_LCTL")
        XCTAssertEqual(keymap.rawKeycode(layer: 0, position: MatrixPosition(row: 7, col: 2)), "KC_LEFT")
        XCTAssertEqual(keymap.rawKeycode(layer: 0, position: MatrixPosition(row: 7, col: 5)), "LT(1, KC_SPC)")
        XCTAssertEqual(keymap.rawKeycode(layer: 1, position: MatrixPosition(row: 5, col: 5)), "KC_LEFT")
        XCTAssertEqual(keymap.rawKeycode(layer: 2, position: MatrixPosition(row: 0, col: 1)), "LSFT(KC_1)")
        // Encoder cells in matrix column 6 are never counted as physical keys.
        XCTAssertEqual(keymap.rawKeycode(layer: 0, position: MatrixPosition(row: 2, col: 6)), "KC_NO")
        XCTAssertEqual(keymap.rawKeycode(layer: 0, position: MatrixPosition(row: 5, col: 6)), "KC_NO")

        // LT(|) layer resolution and hold-source highlighting with the real keymap.
        let resolver = VialLayerResolver(keymap: keymap)
        let spaceLayer = MatrixPosition(row: 7, col: 5) // RT0 LT(1, KC_SPC)
        let symbolLayer = MatrixPosition(row: 7, col: 3) // RT2 LT(2, KC_ENT)
        XCTAssertEqual(resolver.activeLayer(heldPositions: []), 0)
        XCTAssertEqual(resolver.activeLayer(heldPositions: [spaceLayer]), 1)
        XCTAssertEqual(resolver.activeLayer(heldPositions: [symbolLayer]), 2)
        XCTAssertEqual(resolver.activeLayer(heldPositions: [spaceLayer, symbolLayer]), 2)
        XCTAssertEqual(resolver.layerHoldSourcePositions(heldPositions: [spaceLayer], activeLayer: 1), [spaceLayer])
        XCTAssertEqual(
            resolver.layerHoldSourcePositions(heldPositions: [spaceLayer, symbolLayer], activeLayer: 2),
            [spaceLayer, symbolLayer]
        )

        func presentation(keyID: String, layer: Int, shifted: Bool = false) throws -> QMKKeyPresentation {
            let key = try XCTUnwrap(cornix.key(id: keyID))
            return resolver.qmkPresentation(for: key, activeLayer: layer, shifted: shifted)
        }
        XCTAssertEqual(try presentation(keyID: "R10", layer: 1).mainLabel, "←")
        XCTAssertEqual(try presentation(keyID: "R11", layer: 1).mainLabel, "↓")
        XCTAssertEqual(try presentation(keyID: "R12", layer: 1).mainLabel, "↑")
        XCTAssertEqual(try presentation(keyID: "R13", layer: 1).mainLabel, "→")
        XCTAssertEqual(try presentation(keyID: "L01", layer: 2).mainLabel, "!")
        XCTAssertEqual(try presentation(keyID: "R02", layer: 2).mainLabel, "7")
        XCTAssertEqual(try presentation(keyID: "R10", layer: 2).mainLabel, "@")
        XCTAssertEqual(try presentation(keyID: "L00", layer: 0).mainLabel, "Esc")
    }

    func testCornixJSONHasCompleteSchemaFields() throws {
        let url = try XCTUnwrap(presetURL(id: "cornix_lp_48"))
        let raw = try Data(contentsOf: url)
        let object = try XCTUnwrap(JSONSerialization.jsonObject(with: raw) as? [String: Any])
        XCTAssertEqual(object["presetId"] as? String, "cornix_lp_48")
        XCTAssertEqual(object["name"] as? String, "Cornix LP (48 keys)")
        let rawKeys = try XCTUnwrap(object["keys"] as? [[String: Any]])
        XCTAssertEqual(rawKeys.count, 48)
        for rawKey in rawKeys {
            for field in ["id", "matrix", "x", "y", "w", "h", "r", "rx", "ry", "shape", "defaultCode"] {
                XCTAssertNotNil(rawKey[field], "missing field \(field) in \(rawKey["id"] ?? "?")")
            }
            let matrix = try XCTUnwrap(rawKey["matrix"] as? [Int])
            XCTAssertEqual(matrix.count, 2)
            XCTAssertTrue((0..<8).contains(matrix[0]))
            XCTAssertTrue((0..<6).contains(matrix[1]), "column 6 is encoder-only")
        }
        let rawLayers = try XCTUnwrap(object["layers"] as? [[String: Any]])
        XCTAssertEqual(rawLayers.count, 10)
        for layer in rawLayers {
            let keys = try XCTUnwrap(layer["keys"] as? [String: String])
            XCTAssertEqual(keys.count, 48)
        }
    }

    private func finalCenter(of key: KeyDefinition) -> CGPoint {
        let cell = CGRect(x: key.x, y: key.y, width: key.w, height: key.h)
        let bounds = LayoutGeometry.rotatedBounds(
            of: cell,
            degrees: key.r,
            pivot: CGPoint(x: key.x + key.rx, y: key.y + key.ry)
        )
        return CGPoint(x: bounds.midX, y: bounds.midY)
    }

    func testGlassContainerSpacingIsSmallerThanPhysicalKeyGap() {
        let geometry = LayoutGeometry(keys: (try? LayoutPresetStore.loadBundled(.magicKeyboardJIS).keys) ?? [])
        XCTAssertGreaterThan(geometry.physicalKeyGap, 0)
        XCTAssertGreaterThan(geometry.glassContainerSpacing, 0)
        XCTAssertLessThan(geometry.glassContainerSpacing, geometry.physicalKeyGap)
        XCTAssertLessThanOrEqual(
            geometry.glassContainerSpacing,
            geometry.physicalKeyGap * LayoutGeometry.glassSpacingRatioOfGap
        )
        // For 48pt units, adjacent keys are separated by ~4.32pt and glass spacing is ~1.08pt.
        XCTAssertEqual(geometry.physicalKeyGap, 48 * 0.045 * 2, accuracy: 0.001)
        XCTAssertEqual(geometry.glassContainerSpacing, geometry.physicalKeyGap * 0.25, accuracy: 0.001)
    }

    func testInvalidPresetsAreRejectedWithoutCrashing() throws {
        let invalidJSON = Data("{ not json".utf8)
        XCTAssertThrowsError(try LayoutPresetStore.decode(invalidJSON))

        let missingKeys = Data("""
        {"schemaVersion":1,"presetId":"magic_keyboard_jis","name":"x","description":"x","keys":[]}
        """.utf8)
        XCTAssertThrowsError(try LayoutPresetStore.decode(missingKeys))

        let duplicateID = Data("""
        {"schemaVersion":1,"presetId":"magic_keyboard_jis","name":"x","description":"x","keys":[
          {"id":"a","x":0,"y":0,"w":1,"h":1,"r":0,"rx":0,"ry":0,"shape":"rect","defaultCode":"a"},
          {"id":"a","x":1,"y":0,"w":1,"h":1,"r":0,"rx":0,"ry":0,"shape":"rect","defaultCode":"b"}
        ]}
        """.utf8)
        XCTAssertThrowsError(try LayoutPresetStore.decode(duplicateID))
    }

    private func presetURL(id: String) -> URL? {
        if let resourceURL = Bundle.module.resourceURL {
            let direct = resourceURL.appendingPathComponent("Presets/\(id).json")
            if FileManager.default.fileExists(atPath: direct.path) { return direct }
            let flattened = resourceURL.appendingPathComponent("\(id).json")
            if FileManager.default.fileExists(atPath: flattened.path) { return flattened }
        }
        let cwd = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
        let source = cwd.appendingPathComponent("Sources/KeyLensCore/Resources/Presets/\(id).json")
        if FileManager.default.fileExists(atPath: source.path) { return source }
        return nil
    }
}

extension PresetTests {
    func testCornixAllKeysRenderAtUniformKeycapSizeWithAccurateThumbRotation() throws {
        let cornix = try XCTUnwrap(presets[.cornixLP42])
        let geometry = LayoutGeometry(keys: cornix.keys)
        let expectedSize = CGSize(
            width: LayoutGeometry.defaultUnitSize - 2 * LayoutGeometry.keyInsetRatio * LayoutGeometry.defaultUnitSize,
            height: LayoutGeometry.defaultUnitSize - 2 * LayoutGeometry.keyInsetRatio * LayoutGeometry.defaultUnitSize
        )
        var referenceArea: CGFloat?
        let rotatedIDs: Set<String> = ["LT1", "LT2", "RT0", "RT1"]

        for key in cornix.keys {
            // Every key, including the rotated thumb cluster, has the same
            // unrotated keycap dimensions.
            let keycapFrame = geometry.keycapFramePoints(for: key)
            XCTAssertEqual(keycapFrame.width, expectedSize.width, accuracy: 0.0001, "\(key.id) width")
            XCTAssertEqual(keycapFrame.height, expectedSize.height, accuracy: 0.0001, "\(key.id) height")

            let metrics = geometry.keyCapRenderMetrics(for: key)
            XCTAssertEqual(metrics.unrotatedSize.width, expectedSize.width, accuracy: 0.0001, "\(key.id) render width")
            XCTAssertEqual(metrics.unrotatedSize.height, expectedSize.height, accuracy: 0.0001, "\(key.id) render height")

            let bbox = geometry.rotatedKeycapFramePoints(for: key)
            XCTAssertEqual(bbox.size.width, metrics.rotatedSize.width, accuracy: 0.0001)
            XCTAssertEqual(bbox.size.height, metrics.rotatedSize.height, accuracy: 0.0001)

            // Rotation does not move the key's center for the centered Cornix pivots.
            let oldCell = geometry.cellFramePoints(for: key)
            let renderCenter = geometry.rotatedKeycapCenterPoints(for: key)
            XCTAssertEqual(renderCenter.x, oldCell.midX, accuracy: 0.0001, "\(key.id) center x")
            XCTAssertEqual(renderCenter.y, oldCell.midY, accuracy: 0.0001, "\(key.id) center y")

            let radians = key.r * .pi / 180
            let expectedBBoxSide = expectedSize.width * CGFloat(abs(cos(radians)) + abs(sin(radians)))
            let expectedWidth = abs(sin(radians)) < 1e-9 ? expectedSize.width : expectedBBoxSide
            if rotatedIDs.contains(key.id) {
                XCTAssertNotEqual(key.r, 0, "\(key.id) must remain rotated")
                // Same keycap size means the bounding box grows exactly by the
                // rotation projection rather than the keycap being resized.
                XCTAssertEqual(metrics.rotatedSize.width, expectedBBoxSide, accuracy: 0.01, "\(key.id) rotated bbox width")
                XCTAssertEqual(metrics.rotatedSize.height, expectedBBoxSide, accuracy: 0.01, "\(key.id) rotated bbox height")
            } else {
                XCTAssertEqual(metrics.rotatedSize.width, expectedSize.width, accuracy: 0.0001, "\(key.id) unrotated width")
                XCTAssertEqual(metrics.rotatedSize.height, expectedSize.height, accuracy: 0.0001, "\(key.id) unrotated height")
                XCTAssertEqual(expectedWidth, expectedSize.width, accuracy: 0.0001)
            }

            // The explicit rotated shape path fills its axis-aligned bounding box
            // and preserves the keycap area (no bbox-based enlargement).
            let cornerRadius = min(LayoutGeometry.defaultUnitSize * 0.17, expectedSize.width * 0.26)
            let shape = KeyCapShape(metrics: metrics, cornerRadius: cornerRadius)
            let pathRect = CGRect(origin: .zero, size: metrics.rotatedSize)
            let path = shape.path(in: pathRect)
            XCTAssertFalse(path.isEmpty, "\(key.id) path empty")
            let pathBounds = path.boundingRect
            XCTAssertEqual(pathBounds.minX, pathRect.minX, accuracy: 0.01, "\(key.id) path minX")
            XCTAssertEqual(pathBounds.minY, pathRect.minY, accuracy: 0.01, "\(key.id) path minY")
            XCTAssertEqual(pathBounds.width, pathRect.width, accuracy: 0.01, "\(key.id) path width")
            XCTAssertEqual(pathBounds.height, pathRect.height, accuracy: 0.02, "\(key.id) path height")

            let area = sampledArea(of: path, in: pathRect, step: 1.0)
            if let referenceArea {
                XCTAssertEqual(area, referenceArea, accuracy: max(40, referenceArea * 0.04), "\(key.id) rendered keycap area")
            } else {
                referenceArea = area
            }
        }

        // Explicitly confirm the rotated thumb paths are actually rotated (the
        // old bug rendered them as axis-aligned enlarged bounding boxes).
        let lt2 = try XCTUnwrap(cornix.key(id: "LT2"))
        let lt2Metrics = geometry.keyCapRenderMetrics(for: lt2)
        let lt2Shape = KeyCapShape(
            metrics: lt2Metrics,
            cornerRadius: min(LayoutGeometry.defaultUnitSize * 0.17, expectedSize.width * 0.26)
        )
        let lt2Path = lt2Shape.path(in: CGRect(origin: .zero, size: lt2Metrics.rotatedSize))
        let center = CGPoint(x: lt2Metrics.rotatedSize.width / 2, y: lt2Metrics.rotatedSize.height / 2)
        XCTAssertTrue(lt2Path.contains(center))
        // A point near the unrotated square's corner is outside once rotated 16°,
        // while it would be inside an axis-aligned enlarged keycap.
        let unrotatedCornerProbe = CGPoint(
            x: center.x + lt2Metrics.unrotatedSize.width / 2 - 3,
            y: center.y - lt2Metrics.unrotatedSize.height / 2 + 3
        )
        XCTAssertFalse(lt2Path.contains(unrotatedCornerProbe), "LT2 must be drawn rotated, not as an enlarged axis-aligned square")
        let rotatedCornerProbe = CGPoint(
            x: center.x + lt2Metrics.unrotatedSize.width / 2 - 5,
            y: center.y - 5
        )
        XCTAssertTrue(lt2Path.contains(rotatedCornerProbe), "rotated keycap interior should stay filled")
    }

    private func sampledArea(of path: Path, in rect: CGRect, step: CGFloat) -> CGFloat {
        var inside = 0
        var y = rect.minY + step / 2
        while y < rect.maxY {
            var x = rect.minX + step / 2
            while x < rect.maxX {
                if path.contains(CGPoint(x: x, y: y)) { inside += 1 }
                x += step
            }
            y += step
        }
        return CGFloat(inside) * step * step
    }
}
