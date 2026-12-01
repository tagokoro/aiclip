import ClipCore
import SwiftUI

/// 初回起動時の案内: ① アクセシビリティの許可 → ② 呼び出すキー → ③ AI ツールと接続
struct OnboardingView: View {
    @ObservedObject var settings: AppSettings
    @StateObject private var integrations: IntegrationModel
    @State private var step = 0
    @State private var trusted = AXIsProcessTrusted()
    @State private var selected: Set<Integrations.Client> = []
    @State private var connecting = false
    let finish: () -> Void
    private let poll = Timer.publish(every: 1, on: .main, in: .common).autoconnect()

    init(settings: AppSettings, integrations: Integrations, finish: @escaping () -> Void) {
        self.settings = settings
        self.finish = finish
        _integrations = StateObject(wrappedValue: IntegrationModel(integrations: integrations))
        _selected = State(initialValue: Set(Integrations.Client.allCases.filter { integrations.looksAvailable($0) }))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 6) {
                ForEach(0..<3) { i in
                    Capsule().fill(i <= step ? Color.accentColor : Color.secondary.opacity(0.3)).frame(height: 4)
                }
            }
            Group {
                switch step {
                case 0: accessibility
                case 1: hotkey
                default: connect
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            HStack {
                if step > 0 { Button("戻る") { step -= 1 } }
                Spacer()
                if step < 2 {
                    Button(step == 0 && !trusted ? "あとで" : "次へ") { step += 1 }.keyboardShortcut(.defaultAction)
                } else {
                    Button(selected.isEmpty ? "始める" : "接続して始める", action: connectAndFinish)
                        .keyboardShortcut(.defaultAction).disabled(connecting)
                }
            }
        }
        .padding(24)
        .frame(width: 480, height: 380)
        .onReceive(poll) { _ in trusted = AXIsProcessTrusted() }
    }

    var accessibility: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("アクセシビリティを許可してください").font(.title2.weight(.semibold))
            Text("選んだ項目を元のアプリに貼り付ける（⌘V を代わりに押す）ことと、文字入力位置のそばにポップアップを出すことに使います。")
                .fixedSize(horizontal: false, vertical: true)
            Text("「システム設定 → プライバシーとセキュリティ → アクセシビリティ」で AI Clipboard をオンにしてください。")
                .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            HStack {
                Button("システム設定を開く") {
                    let options = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary
                    _ = AXIsProcessTrustedWithOptions(options)
                }
                if trusted {
                    Label("許可されています", systemImage: "checkmark.circle.fill").foregroundStyle(.green)
                }
            }
            Text("許可しなくても使えますが、Enter を押すとクリップボードに入るだけになり、⌘V で自分で貼り付けます。")
                .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
        }
    }

    var hotkey: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("呼び出すキーを選んでください").font(.title2.weight(.semibold))
            Text("貼り付けたい場所でこのキーを押すと、履歴が出ます。クリックしてから、使いたいキーの組み合わせを押してください。")
                .fixedSize(horizontal: false, vertical: true)
            HotkeyRecorder(combo: $settings.hotkey).frame(width: 220, height: 60)
            Text("あとから設定画面でも変えられます。").font(.caption).foregroundStyle(.secondary)
        }
    }

    var connect: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("AI ツールと接続").font(.title2.weight(.semibold))
            Text("接続すると、AI がコマンドや文面を説明付きで履歴に保存するようになります。").fixedSize(horizontal: false, vertical: true)
            ForEach(Integrations.Client.allCases) { client in
                VStack(alignment: .leading, spacing: 2) {
                    Toggle(isOn: Binding(get: { selected.contains(client) },
                                         set: { if $0 { selected.insert(client) } else { selected.remove(client) } })) {
                        HStack {
                            Text(client.displayName)
                            if integrations.installed[client] == true {
                                Text("接続済み").font(.caption).foregroundStyle(.green)
                            }
                        }
                    }
                    if let error = integrations.errors[client] {
                        Text(error).font(.caption).foregroundStyle(.red).fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
            Text("接続した後は、そのツールを再起動してください。").font(.caption).foregroundStyle(.secondary)
        }
    }

    func connectAndFinish() {
        let pending = selected.filter { integrations.installed[$0] != true }
        guard !pending.isEmpty else {
            settings.onboarded = true
            return finish()
        }
        connecting = true
        var remaining = pending.count
        for client in pending {
            integrations.set(client, on: true) {
                remaining -= 1
                guard remaining == 0 else { return }
                connecting = false
                // 失敗したものがあれば画面に残して直してもらう
                if pending.allSatisfy({ integrations.errors[$0] == nil }) {
                    settings.onboarded = true
                    finish()
                }
            }
        }
    }
}
