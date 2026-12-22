import SwiftUI

struct CornixLayerControls: View {
    @ObservedObject var model: AppModel

    var body: some View {
        let index = model.manualLayerIndex
        let style = Binding(
            get: { model.cornixStyles[index, default: .init()] },
            set: { model.cornixStyles[index] = $0 }
        )
        VStack(alignment: .leading, spacing: 8) {
            Text("表示中　\(model.currentLayerDisplayText)")
                .fontWeight(.semibold)
            if model.rawHIDConnected {
                Text("実機に連動中です。手動設定は切断後に使います。")
            } else {
                Text("手動設定を表示します。Raw HID 接続中は実機を優先します。")
            }
            if model.layoutSelection == .automatic {
                Text("自動判定で別の配列に切り替わった場合は、Cornix LP を選ぶと手動設定を使えます。")
            }
            if model.vialRawHIDEnabled && model.fallbackFnLayerEnabled {
                Text("未接続時に Cornix の F13〜F19 を押している間は、L1〜L7 を優先します。")
            }
            if model.positionAdjustmentEnabled {
                Label("長押しを試すには位置調整を終了してください。", systemImage: "move.3d")
            }
            Divider()
            HStack {
                Text("L\(index)")
                    .monospacedDigit()
                TextField("表示名（任意）", text: style.name)
                    .textFieldStyle(.roundedBorder)
                    .accessibilityLabel("レイヤー\(index)の表示名")
                Picker("色", selection: style.accent) {
                    ForEach(CornixAccent.allCases, id: \.self) { accent in
                        Text(accent.rawValue).tag(accent)
                    }
                }
                .frame(width: 135)
            }
            Text("名前と色は KeyLens の表示だけに反映されます。")
            Text("短押しは上の文字、長押しは下のレイヤー番号です。二重枠は長押しの起点、色付きの線は割り当てが変わったキーです。")
            ForEach(model.presentations.filter(\.isLayerTap), id: \.keyID) { key in
                Text("短押しで \(key.mainLabel)、長押し中はレイヤー \(key.layerTarget ?? 0)")
            }
            Text("単独の長押しは約200ミリ秒で判定します。実機の判定と異なる場合があります。")
        }
        .font(BrandTypography.cardCaption)
        .foregroundStyle(BrandPalette.textSecondary)
        .fixedSize(horizontal: false, vertical: true)
    }
}
