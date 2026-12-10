import ClipCore
import Sparkle
import SwiftUI
import UniformTypeIdentifiers

struct SettingsView: View {
    @ObservedObject var settings: AppSettings
    let store: Store
    let integrations: Integrations
    /// 開発中 (swift run) は Info.plist に更新の情報がないので nil
    let updater: SPUUpdater?

    var body: some View {
        TabView {
            GeneralSettings(settings: settings).tabItem { Label("一般", systemImage: "gearshape") }
            DisplaySettings(settings: settings).tabItem { Label("表示", systemImage: "rectangle.grid.1x2") }
            PrivacySettings(settings: settings).tabItem { Label("プライバシー", systemImage: "hand.raised") }
            HistorySettings(settings: settings, store: store).tabItem { Label("履歴", systemImage: "clock") }
            IntegrationSettings(integrations: integrations).tabItem { Label("連携", systemImage: "link") }
            UpdateSettings(updater: updater).tabItem { Label("アップデート", systemImage: "arrow.triangle.2.circlepath") }
        }
        .padding(20)
        .frame(width: 560, height: 400)
    }
}

struct DisplaySettings: View {
    @ObservedObject var settings: AppSettings

    var body: some View {
        Form {
            SwiftUI.Picker("ポップアップに出す件数", selection: $settings.pickerLimit) {
                ForEach([20, 50, 100, 200, 500], id: \.self) { Text("\($0) 件").tag($0) }
            }
            Text("新しい順にこの件数まで出します。検索すると、出していない項目も探せます。").font(.caption).foregroundStyle(.secondary)
            SwiftUI.Picker("一覧に出す情報", selection: $settings.listInfo) {
                Text("説明だけ").tag(ListInfo.summary)
                Text("説明と種類").tag(ListInfo.kind)
                Text("説明と、種類・時刻・貼り付け先").tag(ListInfo.details)
            }
            SwiftUI.Picker("行の詰め具合", selection: $settings.density) {
                Text("標準").tag(RowDensity.standard)
                Text("コンパクト").tag(RowDensity.compact)
            }
            .pickerStyle(.segmented)
            SwiftUI.Picker("明るさ", selection: $settings.appearance) {
                Text("システムに合わせる").tag(Appearance.system)
                Text("ライト").tag(Appearance.light)
                Text("ダーク").tag(Appearance.dark)
            }
            .pickerStyle(.segmented)
            SwiftUI.Picker("出す位置", selection: $settings.pickerPosition) {
                Text("文字入力位置のそば").tag(PickerPosition.caret)
                Text("マウスのそば").tag(PickerPosition.mouse)
                Text("画面の中央").tag(PickerPosition.center)
            }
            Text("文字入力位置がわからないアプリでは、マウスのそばに出します。").font(.caption).foregroundStyle(.secondary)
        }
    }
}

struct UpdateSettings: View {
    let updater: SPUUpdater?
    @State private var autoCheck = false
    @State private var autoDownload = false

    var version: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "-"
    }

    var body: some View {
        Form {
            LabeledContent("今のバージョン", value: version)
            if let updater {
                Toggle("自動でアップデートを確認", isOn: $autoCheck)
                    .onChange(of: autoCheck) { updater.automaticallyChecksForUpdates = $0 }
                Toggle("見つかったら自動でダウンロードしてインストール", isOn: $autoDownload)
                    .onChange(of: autoDownload) { updater.automaticallyDownloadsUpdates = $0 }
                    .disabled(!autoCheck)
                LabeledContent("最後に確認した日時") {
                    Text(updater.lastUpdateCheckDate.map(addedAtFull) ?? String(localized: "まだ確認していません"))
                }
                Button("今すぐ確認") { updater.checkForUpdates() }
            } else {
                Text("開発中のビルドなので、アップデートは確認しません。").foregroundStyle(.secondary)
            }
        }
        .onAppear {
            autoCheck = updater?.automaticallyChecksForUpdates ?? false
            autoDownload = updater?.automaticallyDownloadsUpdates ?? false
        }
    }
}

struct GeneralSettings: View {
    @ObservedObject var settings: AppSettings

    var body: some View {
        Form {
            LabeledContent("呼び出すキー") {
                VStack(alignment: .leading, spacing: 6) {
                    HotkeyRecorder(combo: $settings.hotkey).frame(width: 220, height: 60)
                    HStack {
                        Text("クリックしてから、使いたいキーの組み合わせを押してください。").font(.caption).foregroundStyle(.secondary)
                    }
                    Button("初期値（\(KeyCombo.default.label)）に戻す") {
                        if HotkeyManager.shared.apply(.default) == nil { settings.hotkey = .default }
                    }
                    .disabled(settings.hotkey == .default)
                }
            }
            Toggle("ログイン時に起動", isOn: Binding(get: { settings.launchAtLogin }, set: { settings.launchAtLogin = $0 }))
        }
    }
}

struct PrivacySettings: View {
    @ObservedObject var settings: AppSettings
    @State private var selection: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Toggle("手でコピーしたものも履歴に入れる（非推奨）", isOn: $settings.watchEnabled)
            Text("手でコピーしたものにはパスワードや個人情報が入りえます。履歴はこの Mac に暗号化せずに保存され、Claude Code のようにファイルを読める AI ツールからは読めてしまいます。オフにすると、記録済みのもの（ピン留め以外）もすぐに消します。")
                .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            Divider()
            // 除外するアプリは、記録している時だけ意味がある
            Group {
                Text("次のアプリでコピーしたものは記録しません。").font(.callout)
                List(settings.excludedApps, id: \.self, selection: $selection) { id in
                    HStack {
                        if let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: id) {
                            Image(nsImage: NSWorkspace.shared.icon(forFile: url.path)).resizable().frame(width: 18, height: 18)
                            Text(FileManager.default.displayName(atPath: url.path))
                        } else {
                            Image(systemName: "app.dashed").frame(width: 18)
                            Text(id).foregroundStyle(.secondary)
                        }
                    }
                }
                .frame(minHeight: 100)
                HStack {
                    Button("アプリを追加…", action: addApp)
                    Button("外す") {
                        settings.excludedApps.removeAll { $0 == selection }
                        selection = nil
                    }
                    .disabled(selection == nil)
                }
                Text("パスワード管理アプリが「記録しない」と印を付けたコピーと、よくある形の API キーや秘密鍵は、ここにないアプリでも記録しません。ただし、すべての秘密情報を見分けられるわけではありません。")
                    .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
            .disabled(!settings.watchEnabled)
        }
    }

    func addApp() {
        let panel = NSOpenPanel()
        panel.directoryURL = URL(fileURLWithPath: "/Applications")
        panel.allowedContentTypes = [.application]
        panel.allowsMultipleSelection = true
        guard panel.runModal() == .OK else { return }
        for url in panel.urls {
            if let id = Bundle(url: url)?.bundleIdentifier, !settings.excludedApps.contains(id) {
                settings.excludedApps.append(id)
            }
        }
    }
}

struct HistorySettings: View {
    @ObservedObject var settings: AppSettings
    let store: Store
    @State private var confirmDelete = false

    var body: some View {
        Form {
            SwiftUI.Picker("保存する件数", selection: $settings.maxItems) {
                ForEach([100, 300, 500, 1000, 3000], id: \.self) { Text("\($0) 件").tag($0) }
            }
            SwiftUI.Picker("保存する期間", selection: $settings.retentionDays) {
                Text("無期限").tag(0)
                ForEach([1, 7, 30, 90], id: \.self) { Text("\($0) 日").tag($0) }
            }
            SwiftUI.Picker("手でコピーしたものを保存する期間", selection: $settings.watchRetentionHours) {
                Text("1 時間").tag(1)
                Text("1 日").tag(24)
                Text("7 日").tag(168)
                Text("上の期間に合わせる").tag(0)
            }
            Text("パスワードなどが入りうるので、短めがおすすめです。").font(.caption).foregroundStyle(.secondary)
            Text("ピン留めした項目は、件数や期間を超えても消えません。").font(.caption).foregroundStyle(.secondary)
            Button("履歴をすべて削除…", role: .destructive) { confirmDelete = true }
        }
        .onChange(of: settings.maxItems) { _ in applyLimits() }
        .onChange(of: settings.retentionDays) { _ in applyLimits() }
        .onChange(of: settings.watchRetentionHours) { _ in applyLimits() }
        .confirmationDialog("履歴をすべて削除しますか？", isPresented: $confirmDelete) {
            Button("ピン留め以外を削除", role: .destructive) { try? store.deleteAll(includingPinned: false) }
            Button("ピン留めも含めて削除", role: .destructive) { try? store.deleteAll(includingPinned: true) }
        } message: {
            Text("削除した履歴は元に戻せません。")
        }
    }

    func applyLimits() {
        store.maxItems = settings.maxItems
        store.retentionDays = settings.retentionDays
        store.watchRetentionHours = settings.watchRetentionHours
        try? store.prune()
        Store.postChanged()
    }
}

/// AI ツールとの接続。オンボーディングと設定画面の両方で使う。
final class IntegrationModel: ObservableObject {
    let integrations: Integrations
    @Published var installed: [Integrations.Client: Bool] = [:]
    @Published var errors: [Integrations.Client: String] = [:]
    @Published var busy: Integrations.Client?

    init(integrations: Integrations) {
        self.integrations = integrations
        refresh()
    }

    func refresh() {
        for c in Integrations.Client.allCases { installed[c] = integrations.isInstalled(c) }
    }

    /// claude コマンドの実行などで待たされるので、裏で動かす。
    func set(_ client: Integrations.Client, on: Bool, done: (() -> Void)? = nil) {
        busy = client
        errors[client] = nil
        DispatchQueue.global(qos: .userInitiated).async { [integrations] in
            var message: String?
            do { try on ? integrations.install(client) : integrations.uninstall(client) } catch { message = "\(error)" }
            DispatchQueue.main.async {
                self.errors[client] = message
                self.busy = nil
                self.refresh()
                done?()
            }
        }
    }
}

struct IntegrationSettings: View {
    @StateObject private var model: IntegrationModel

    init(integrations: Integrations) {
        _model = StateObject(wrappedValue: IntegrationModel(integrations: integrations))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("AI ツールと接続すると、AI が説明付きで履歴に保存できるようになります。").font(.callout)
            ForEach(Integrations.Client.allCases) { client in
                IntegrationRow(client: client, model: model)
            }
            Spacer()
            Text("接続・解除の後は、そのツールを再起動してください。設定ファイルは書き換える前にバックアップを取ります。")
                .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
        }
    }
}

struct IntegrationRow: View {
    let client: Integrations.Client
    @ObservedObject var model: IntegrationModel

    var body: some View {
        let on = model.installed[client] ?? false
        VStack(alignment: .leading, spacing: 2) {
            HStack {
                Image(systemName: on ? "checkmark.circle.fill" : "circle").foregroundStyle(on ? .green : .secondary)
                VStack(alignment: .leading, spacing: 0) {
                    Text(client.displayName)
                    Text(client.hasHook ? "MCP ＋ 保存し忘れを拾うフック" : "MCP").font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
                if model.busy == client { ProgressView().controlSize(.small) }
                Button(on ? "解除" : "接続") { model.set(client, on: !on) }.disabled(model.busy != nil)
            }
            if let error = model.errors[client] {
                Text(error).font(.caption).foregroundStyle(.red).fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}
