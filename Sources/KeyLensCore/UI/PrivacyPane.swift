import SwiftUI
import UniformTypeIdentifiers

struct PrivacyPane: View {
    @ObservedObject var model: AppModel
    @State private var selectionError = false

    var body: some View {
        VStack(spacing: 14) {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Label(model.privacyStatus, systemImage: model.isInputSuppressed ? "pause.circle" : "keyboard")
                        .font(BrandTypography.cardTitle)
                    Spacer()
                    Button(model.isPaused ? "打鍵表示を再開" : "打鍵表示を一時停止") {
                        model.isPaused.toggle()
                    }
                }
                Picker("一時停止・再開のショートカット", selection: $model.pauseShortcut) {
                    ForEach(PauseShortcut.allCases, id: \.self) { shortcut in
                        Text(shortcut.spec.displayString).tag(shortcut)
                    }
                }
                if model.pauseShortcutUnavailable {
                    Text("登録できませんでした。別のショートカットを選んでください。")
                }
                Divider()
                Toggle("修飾キーのみ表示", isOn: $model.modifiersOnly)
                    .toggleStyle(.switch)
                note("Shift、Control、Option、Command のみ表示します。Raw HID の位置表示はオフになります。")
            }
            .brandCard()
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Text("自動停止").font(BrandTypography.cardTitle)
                    Spacer()
                    Button("除外アプリを追加…", action: chooseApplication)
                }
                note("macOS のセキュア入力を検出したときと、除外アプリが最前面にある間は表示を止めます。すべてのパスワード欄を検出できるわけではなく、切り替え時に表示が遅れて消える場合があります。機密情報の入力前には手動で一時停止してください。")
                if selectionError { Text("アプリの識別子を取得できませんでした。") }
                ForEach(model.excludedApps.sorted(), id: \.self) { id in
                    Divider()
                    HStack {
                        Text(id).lineLimit(2)
                        Spacer()
                        Button("削除") { model.excludedApps.remove(id) }
                            .accessibilityLabel(id + " を除外リストから削除")
                    }
                }
            }
            .brandCard()
        }
        .foregroundStyle(BrandPalette.textPrimary)
    }

    private func note(_ text: String) -> some View {
        Text(text).font(.callout).foregroundStyle(BrandPalette.textSecondary)
            .fixedSize(horizontal: false, vertical: true)
    }

    private func chooseApplication() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.applicationBundle]
        panel.directoryURL = URL(fileURLWithPath: "/Applications")
        guard panel.runModal() == .OK else { return }
        guard let url = panel.url, let id = Bundle(url: url)?.bundleIdentifier else {
            selectionError = true
            return
        }
        selectionError = false
        model.excludedApps.insert(id)
    }
}
