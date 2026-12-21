import Foundation

public enum VialDefinitionParseError: Error, LocalizedError, Equatable {
    case invalidJSON(String)
    case missingMatrix
    case missingKeymap
    case emptyPhysicalKeys

    public var errorDescription: String? {
        switch self {
        case .invalidJSON(let detail): return "Vial 定義 JSON を解析できません: \(detail)"
        case .missingMatrix: return "Vial 定義に matrix (rows/cols) がありません"
        case .missingKeymap: return "Vial 定義に layouts.keymap がありません"
        case .emptyPhysicalKeys: return "Vial 定義に物理キーが定義されていません"
        }
    }
}

/// One entry in `vial.json`'s `layouts.labels`, matching VIA/Vial's option bit
/// packing rules (`vial-gui/src/main/python/editor/layout_editor.py`).
public enum VialLayoutOptionSpec: Equatable, Sendable {
    case boolean(label: String)
    case select(label: String, choices: [String])

    /// Number of bits this option occupies in `VIA_LAYOUT_OPTIONS`.
    /// Single-choice metadata entries such as Cornix LP's
    /// `["Firmware Version", "V1.12"]` consume 0 bits.
    public var bitCount: Int {
        switch self {
        case .boolean:
            return 1
        case .select(_, let choices):
            let maxIndex = max(0, choices.count - 1)
            guard maxIndex > 0 else { return 0 }
            return Int.bitWidth - maxIndex.leadingZeroBitCount
        }
    }
}

/// Physical key parsed from a KLE (`layouts.keymap`) row inside `vial.json`.
/// Coordinates `(x, y, w, h, x2, y2, w2, h2)` and global rotation origin
/// `(rx, ry)` with clockwise angle `r` (degrees) match `kle_serial.py`.
public struct VialKLEKey: Equatable, Sendable {
    public let matrix: MatrixPosition
    public let x: Double
    public let y: Double
    public let w: Double
    public let h: Double
    public let x2: Double
    public let y2: Double
    public let w2: Double
    public let h2: Double
    public let r: Double
    public let rx: Double
    public let ry: Double
    public let layoutOptionIndex: Int?
    public let layoutOptionChoice: Int?

    public init(
        matrix: MatrixPosition,
        x: Double,
        y: Double,
        w: Double = 1,
        h: Double = 1,
        x2: Double = 0,
        y2: Double = 0,
        w2: Double? = nil,
        h2: Double? = nil,
        r: Double = 0,
        rx: Double = 0,
        ry: Double = 0,
        layoutOptionIndex: Int? = nil,
        layoutOptionChoice: Int? = nil
    ) {
        self.matrix = matrix
        self.x = x
        self.y = y
        self.w = w
        self.h = h
        self.x2 = x2
        self.y2 = y2
        self.w2 = w2 ?? w
        self.h2 = h2 ?? h
        self.r = r
        self.rx = rx
        self.ry = ry
        self.layoutOptionIndex = layoutOptionIndex
        self.layoutOptionChoice = layoutOptionChoice
    }

    /// Converts KLE's global rotation `(rx, ry)` around an external pivot into a
    /// KeyLens `KeyDefinition` rotated by the same angle `r` around its own
    /// centered local pivot `(w/2, h/2)`.
    ///
    /// Rigid-body equivalence: rotating rectangle `(x, y, w, h)` around global
    /// origin `(rx, ry)` by `r` moves its center from `(x + w/2, y + h/2)` to
    /// `(cx', cy')` while rotating its orientation by `r`. Placing the same
    /// `w x h` rectangle centered at `(cx', cy')` with local pivot `(w/2, h/2)`
    /// produces the exact same four corners while satisfying KeyLens's local
    /// pivot invariant (`0 <= rx <= w`, `0 <= ry <= h`).
    public func toKeyDefinition(id: String, defaultCode: String) -> KeyDefinition {
        let isReverseLEnter = abs(x2 - (-0.25)) < 0.05
            && abs(y2) < 0.05
            && abs(w - 1.25) < 0.05
            && abs(h - 2.0) < 0.05
            && abs(w2 - 1.5) < 0.05
            && abs(h2 - 1.0) < 0.05
            && abs(r) < 0.001

        let baseX = isReverseLEnter ? (x + x2) : x
        let baseY = y
        let baseW = isReverseLEnter ? w2 : max(0.25, w)
        let baseH = max(0.25, h)
        let shape: KeyShape = isReverseLEnter ? .jisEnter : .rect

        let unrotatedCenterX = baseX + baseW / 2.0
        let unrotatedCenterY = baseY + baseH / 2.0
        let finalCenterX: Double
        let finalCenterY: Double
        if abs(r) > 1e-9 {
            let radians = r * .pi / 180.0
            let cosR = cos(radians)
            let sinR = sin(radians)
            let dx = unrotatedCenterX - rx
            let dy = unrotatedCenterY - ry
            finalCenterX = rx + dx * cosR - dy * sinR
            finalCenterY = ry + dx * sinR + dy * cosR
        } else {
            finalCenterX = unrotatedCenterX
            finalCenterY = unrotatedCenterY
        }

        let finalX = finalCenterX - baseW / 2.0
        let finalY = finalCenterY - baseH / 2.0
        let localRX = abs(r) > 1e-9 ? baseW / 2.0 : 0.0
        let localRY = abs(r) > 1e-9 ? baseH / 2.0 : 0.0

        return KeyDefinition(
            id: id,
            matrix: matrix,
            x: Self.roundCoord(finalX),
            y: Self.roundCoord(finalY),
            w: Self.roundCoord(baseW),
            h: Self.roundCoord(baseH),
            r: Self.roundCoord(r),
            rx: Self.roundCoord(localRX),
            ry: Self.roundCoord(localRY),
            shape: shape,
            defaultCode: defaultCode
        )
    }

    private static func roundCoord(_ value: Double) -> Double {
        let rounded = (value * 1_000_000).rounded() / 1_000_000
        return abs(rounded) < 1e-9 ? 0.0 : rounded
    }
}

/// Parsed keyboard definition fetched from Vial firmware (`vial.json`).
public struct VialKeyboardDefinition: Equatable, Sendable {
    public let name: String
    public let vendorID: Int?
    public let productID: Int?
    public let rows: Int
    public let cols: Int
    public let layoutOptionsSpec: [VialLayoutOptionSpec]
    public let keys: [VialKLEKey]
    public let encoderCount: Int
    public let activeLayoutOptionsMask: UInt32

    public init(
        name: String,
        vendorID: Int? = nil,
        productID: Int? = nil,
        rows: Int,
        cols: Int,
        layoutOptionsSpec: [VialLayoutOptionSpec] = [],
        keys: [VialKLEKey],
        encoderCount: Int = 0,
        activeLayoutOptionsMask: UInt32 = 0
    ) {
        self.name = name
        self.vendorID = vendorID
        self.productID = productID
        self.rows = rows
        self.cols = cols
        self.layoutOptionsSpec = layoutOptionsSpec
        self.keys = keys
        self.encoderCount = encoderCount
        self.activeLayoutOptionsMask = activeLayoutOptionsMask
    }

    public var layoutOptionBitCount: Int {
        layoutOptionsSpec.reduce(0) { $0 + $1.bitCount }
    }

    public func withLayoutOptionsMask(_ mask: UInt32) -> VialKeyboardDefinition {
        VialKeyboardDefinition(
            name: name,
            vendorID: vendorID,
            productID: productID,
            rows: rows,
            cols: cols,
            layoutOptionsSpec: layoutOptionsSpec,
            keys: keys,
            encoderCount: encoderCount,
            activeLayoutOptionsMask: mask
        )
    }

    /// Unpacks `VIA_LAYOUT_OPTIONS` bitmask into per-option choices matching
    /// VIA/Vial's reverse-order packing.
    public func unpackLayoutOptions(_ mask: UInt32) -> [Int] {
        var remaining = mask
        var values = [Int](repeating: 0, count: layoutOptionsSpec.count)
        for index in stride(from: layoutOptionsSpec.count - 1, through: 0, by: -1) {
            let bits = layoutOptionsSpec[index].bitCount
            guard bits > 0 else {
                values[index] = 0
                continue
            }
            let bitMask: UInt32 = bits >= 32 ? UInt32.max : ((UInt32(1) << UInt32(bits)) - 1)
            values[index] = Int(remaining & bitMask)
            remaining >>= UInt32(min(bits, 31))
            if bits >= 32 { remaining = 0 }
        }
        return values
    }

    /// Physical keys active under `activeLayoutOptionsMask`, deduplicated by
    /// matrix coordinate.
    public func activeKeys() -> [VialKLEKey] {
        let choices = unpackLayoutOptions(activeLayoutOptionsMask)
        var seen = Set<MatrixPosition>()
        var result: [VialKLEKey] = []
        result.reserveCapacity(keys.count)
        for key in keys {
            if let optionIndex = key.layoutOptionIndex,
               let optionChoice = key.layoutOptionChoice {
                let selected = (optionIndex >= 0 && optionIndex < choices.count)
                    ? choices[optionIndex]
                    : 0
                guard optionChoice == selected else { continue }
            }
            guard seen.insert(key.matrix).inserted else { continue }
            result.append(key)
        }
        return result
    }

    /// Builds a validated `KeyLayoutPreset` from this live Vial definition.
    /// When `basePreset` is provided, matching matrix positions inherit their
    /// stable key IDs and fallback default codes so existing lookups and
    /// bundled fallback layers remain intact.
    public func toLayoutPreset(
        presetID: LayoutPresetID = .cornixLP42,
        basePreset: KeyLayoutPreset? = nil,
        deviceName: String? = nil
    ) -> KeyLayoutPreset {
        var baseByMatrix: [MatrixPosition: KeyDefinition] = [:]
        if let basePreset {
            for key in basePreset.keys {
                if let matrix = key.matrix {
                    baseByMatrix[matrix] = key
                }
            }
        }

        let active = activeKeys()
        var usedIDs = Set<String>()
        var definitions: [KeyDefinition] = []
        definitions.reserveCapacity(active.count)

        for kleKey in active {
            let baseKey = baseByMatrix[kleKey.matrix]
            var keyID = baseKey?.id ?? "M\(kleKey.matrix.row)_\(kleKey.matrix.col)"
            if !usedIDs.insert(keyID).inserted {
                keyID = "M\(kleKey.matrix.row)_\(kleKey.matrix.col)"
                usedIDs.insert(keyID)
            }
            let defaultCode = baseKey?.defaultCode ?? "KC_NO"
            definitions.append(kleKey.toKeyDefinition(id: keyID, defaultCode: defaultCode))
        }

        let filteredLayers: [PresetLayer]? = basePreset?.layers?.map { layer in
            let kept = layer.keys.filter { usedIDs.contains($0.key) }
            return PresetLayer(name: layer.name, keys: kept)
        }

        let trimmedName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let preferredName: String
        if let deviceName, !deviceName.isEmpty,
           (trimmedName.isEmpty || trimmedName.caseInsensitiveCompare("HID Keyboard") == .orderedSame) {
            preferredName = "\(deviceName) (Vial HID・\(definitions.count)キー)"
        } else if !trimmedName.isEmpty {
            preferredName = "\(trimmedName) (Vial HID・\(definitions.count)キー)"
        } else {
            preferredName = basePreset?.name ?? "Vial HID (\(definitions.count) keys)"
        }

        return KeyLayoutPreset(
            schemaVersion: 1,
            presetId: presetID,
            name: preferredName,
            description: "Vial Raw HID（CMD_VIAL_GET_SIZE / CMD_VIAL_GET_DEFINITION）から実機取得した物理レイアウト",
            matrix: MatrixDimensions(rows: rows, cols: cols),
            keys: definitions,
            layers: filteredLayers,
            labelStyle: basePreset?.labelStyle
        )
    }
}

/// Parses Vial firmware `vial.json` definitions (KLE `layouts.keymap`) into
/// `VialKeyboardDefinition`. Matches `vial-gui`'s `kle_serial.py` and
/// `protocol/keyboard_comm.py`.
public enum VialDefinitionParser {
    /// KLE legend reordering table indexed by `align` (0...7), matching
    /// `vial-gui/src/main/python/kle_serial.py`.
    private static let labelMap: [[Int]] = [
        [0, 6, 2, 8, 9, 11, 3, 5, 1, 4, 7, 10], // 0 = no centering
        [1, 7, -1, -1, 9, 11, 4, -1, -1, -1, -1, 10], // 1 = center x
        [3, -1, 5, -1, 9, 11, -1, -1, 4, -1, -1, 10], // 2 = center y
        [4, -1, -1, -1, 9, 11, -1, -1, -1, -1, -1, 10], // 3 = center x & y
        [0, 6, 2, 8, 10, -1, 3, 5, 1, 4, 7, -1], // 4 = center front (default)
        [1, 7, -1, -1, 10, -1, 4, -1, -1, -1, -1, -1], // 5 = center front & x
        [3, -1, 5, -1, 10, -1, -1, -1, 4, -1, -1, -1], // 6 = center front & y
        [4, -1, -1, -1, 10, -1, -1, -1, -1, -1, -1, -1] // 7 = center front & x & y
    ]

    public static func parseCompressedXZ(
        _ compressed: Data,
        layoutOptionsMask: UInt32 = 0
    ) throws -> VialKeyboardDefinition {
        let jsonData = try VialProtocol.decompressVialDefinition(compressed)
        return try parse(data: jsonData, layoutOptionsMask: layoutOptionsMask)
    }

    public static func parse(
        data: Data,
        layoutOptionsMask: UInt32 = 0
    ) throws -> VialKeyboardDefinition {
        let object: Any
        do {
            object = try JSONSerialization.jsonObject(with: data, options: [])
        } catch {
            throw VialDefinitionParseError.invalidJSON(error.localizedDescription)
        }
        guard let root = object as? [String: Any] else {
            throw VialDefinitionParseError.invalidJSON("root must be a JSON object")
        }
        guard let matrixDict = root["matrix"] as? [String: Any],
              let rows = (matrixDict["rows"] as? NSNumber)?.intValue,
              let cols = (matrixDict["cols"] as? NSNumber)?.intValue,
              rows > 0, cols > 0 else {
            throw VialDefinitionParseError.missingMatrix
        }
        guard let layouts = root["layouts"] as? [String: Any],
              let keymapRows = layouts["keymap"] as? [Any] else {
            throw VialDefinitionParseError.missingKeymap
        }

        let name = (root["name"] as? String) ?? "Vial Keyboard"
        let vendorID = parseHexOrInt(root["vendorId"])
        let productID = parseHexOrInt(root["productId"])
        let optionsSpec = parseLayoutLabels(layouts["labels"])

        let (keys, encoderCount) = parseKLE(
            rows: keymapRows,
            matrixRows: rows,
            matrixCols: cols
        )
        guard !keys.isEmpty else {
            throw VialDefinitionParseError.emptyPhysicalKeys
        }

        return VialKeyboardDefinition(
            name: name,
            vendorID: vendorID,
            productID: productID,
            rows: rows,
            cols: cols,
            layoutOptionsSpec: optionsSpec,
            keys: keys,
            encoderCount: encoderCount,
            activeLayoutOptionsMask: layoutOptionsMask
        )
    }

    private static func parseLayoutLabels(_ raw: Any?) -> [VialLayoutOptionSpec] {
        guard let entries = raw as? [Any] else { return [] }
        var specs: [VialLayoutOptionSpec] = []
        for entry in entries {
            if let label = entry as? String {
                specs.append(.boolean(label: label))
            } else if let list = entry as? [String], let label = list.first {
                specs.append(.select(label: label, choices: Array(list.dropFirst())))
            }
        }
        return specs
    }

    private static func parseHexOrInt(_ raw: Any?) -> Int? {
        if let number = raw as? NSNumber {
            return number.intValue
        }
        if let string = raw as? String {
            let trimmed = string.trimmingCharacters(in: .whitespacesAndNewlines)
            if trimmed.lowercased().hasPrefix("0x") {
                return Int(trimmed.dropFirst(2), radix: 16)
            }
            return Int(trimmed)
        }
        return nil
    }

    private static func reorderLabels(_ parts: [String], align: Int) -> [String?] {
        let clampedAlign = max(0, min(align, labelMap.count - 1))
        let mapping = labelMap[clampedAlign]
        var result = [String?](repeating: nil, count: 12)
        for (index, part) in parts.enumerated() where index < mapping.count {
            let target = mapping[index]
            if target >= 0, !part.isEmpty {
                result[target] = part
            }
        }
        return result
    }

    private static func parsePair(_ text: String?) -> (Int, Int)? {
        guard let text else { return nil }
        let parts = text.split(separator: ",", maxSplits: 1, omittingEmptySubsequences: false)
        guard parts.count == 2,
              let first = Int(parts[0].trimmingCharacters(in: .whitespaces)),
              let second = Int(parts[1].trimmingCharacters(in: .whitespaces)) else {
            return nil
        }
        return (first, second)
    }

    private static func doubleValue(_ value: Any?) -> Double? {
        (value as? NSNumber)?.doubleValue
    }

    private static func parseKLE(
        rows: [Any],
        matrixRows: Int,
        matrixCols: Int
    ) -> (keys: [VialKLEKey], encoderCount: Int) {
        var curX = 0.0
        var curY = 0.0
        var curW = 1.0
        var curH = 1.0
        var curX2 = 0.0
        var curY2 = 0.0
        var curW2 = 0.0
        var curH2 = 0.0
        var curR = 0.0
        var curRX = 0.0
        var curRY = 0.0
        var clusterX = 0.0
        var clusterY = 0.0
        var curDecal = false
        var align = 4

        var keys: [VialKLEKey] = []
        var maxEncoderIndex = -1

        for rowItem in rows {
            guard let row = rowItem as? [Any] else {
                // First element may be a KLE metadata dictionary; ignore.
                continue
            }
            for item in row {
                if let labelString = item as? String {
                    let effW2 = curW2 == 0 ? curW : curW2
                    let effH2 = curH2 == 0 ? curH : curH2
                    let labels = reorderLabels(labelString.components(separatedBy: "\n"), align: align)

                    if labels[4] == "e" {
                        if let (encoderIdx, _) = parsePair(labels[0]), encoderIdx >= 0 {
                            maxEncoderIndex = max(maxEncoderIndex, encoderIdx)
                        }
                    } else if !curDecal,
                              let (rowIdx, colIdx) = parsePair(labels[0]),
                              rowIdx >= 0, rowIdx < matrixRows,
                              colIdx >= 0, colIdx < matrixCols {
                        let optionPair = parsePair(labels[8])
                        keys.append(VialKLEKey(
                            matrix: MatrixPosition(row: rowIdx, col: colIdx),
                            x: curX,
                            y: curY,
                            w: curW,
                            h: curH,
                            x2: curX2,
                            y2: curY2,
                            w2: effW2,
                            h2: effH2,
                            r: curR,
                            rx: curRX,
                            ry: curRY,
                            layoutOptionIndex: optionPair?.0,
                            layoutOptionChoice: optionPair?.1
                        ))
                    }

                    curX += curW
                    curW = 1.0
                    curH = 1.0
                    curX2 = 0.0
                    curY2 = 0.0
                    curW2 = 0.0
                    curH2 = 0.0
                    curDecal = false
                } else if let props = item as? [String: Any] {
                    if let r = doubleValue(props["r"]) {
                        curR = r
                    }
                    if let rx = doubleValue(props["rx"]) {
                        curRX = rx
                        clusterX = rx
                        curX = clusterX
                        curY = clusterY
                    }
                    if let ry = doubleValue(props["ry"]) {
                        curRY = ry
                        clusterY = ry
                        curX = clusterX
                        curY = clusterY
                    }
                    if let a = (props["a"] as? NSNumber)?.intValue {
                        align = a
                    }
                    if let dx = doubleValue(props["x"]) {
                        curX += dx
                    }
                    if let dy = doubleValue(props["y"]) {
                        curY += dy
                    }
                    if let w = doubleValue(props["w"]) {
                        curW = w
                        curW2 = w
                    }
                    if let h = doubleValue(props["h"]) {
                        curH = h
                        curH2 = h
                    }
                    if let x2 = doubleValue(props["x2"]) {
                        curX2 = x2
                    }
                    if let y2 = doubleValue(props["y2"]) {
                        curY2 = y2
                    }
                    if let w2 = doubleValue(props["w2"]) {
                        curW2 = w2
                    }
                    if let h2 = doubleValue(props["h2"]) {
                        curH2 = h2
                    }
                    if let d = props["d"] as? Bool {
                        curDecal = d
                    }
                }
            }
            curY += 1.0
            curX = curRX
        }

        return (keys, maxEncoderIndex + 1)
    }
}
