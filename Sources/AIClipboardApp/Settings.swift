import AppKit
import ClipCore
import ServiceManagement

/// アプリの設定。CLI (MCP・フック) も上限と保存期間を読むので、保存先は Store.defaultsDomain に揃える。
final class AppSettings: ObservableObject {
    static let shared = AppSettings()

    /// パスワード管理アプリとキーチェーンは最初から記録しない。
    static let defaultExcludedApps = [
        "com.1password.1password", "com.agilebits.onepassword7", "com.bitwarden.desktop", "com.lastpass.LastPass",
        "com.apple.keychainaccess", "com.apple.Passwords",
    ]

    let defaults: UserDefaults

    @Published var hotkey: KeyCombo { didSet { save(hotkey, "hotkey") } }
    @Published var watchEnabled: Bool { didSet { defaults.set(watchEnabled, forKey: "watchEnabled") } }
    @Published var excludedApps: [String] { didSet { defaults.set(excludedApps, forKey: "excludedApps") } }
    @Published var maxItems: Int { didSet { defaults.set(maxItems, forKey: "maxItems") } }
    @Published var retentionDays: Int { didSet { defaults.set(retentionDays, forKey: "retentionDays") } }
    @Published var onboarded: Bool { didSet { defaults.set(onboarded, forKey: "onboarded") } }

    init() {
        defaults = Store.sharedDefaults
        defaults.register(defaults: ["watchEnabled": true, "maxItems": 500, "retentionDays": 0,
                                     "excludedApps": AppSettings.defaultExcludedApps])
        hotkey = (defaults.data(forKey: "hotkey")).flatMap { try? JSONDecoder().decode(KeyCombo.self, from: $0) } ?? .default
        watchEnabled = defaults.bool(forKey: "watchEnabled")
        excludedApps = defaults.stringArray(forKey: "excludedApps") ?? AppSettings.defaultExcludedApps
        maxItems = defaults.integer(forKey: "maxItems")
        retentionDays = defaults.integer(forKey: "retentionDays")
        onboarded = defaults.bool(forKey: "onboarded")
    }

    private func save<T: Encodable>(_ value: T, _ key: String) {
        defaults.set(try? JSONEncoder().encode(value), forKey: key)
    }

    // MARK: - ログイン時に起動

    var launchAtLogin: Bool {
        get { SMAppService.mainApp.status == .enabled }
        set {
            objectWillChange.send()
            do {
                if newValue { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
            } catch {
                NSLog("launch at login: \(error)")
            }
        }
    }

    // MARK: - 試作版からの引き継ぎ (初回だけ)

    /// 試作版の ~/.ai-clipboard/config.json の hotkey と history.jsonl を取り込む。
    func migrateLegacy(into store: Store) {
        // AICLIP_HOME で別の保存先を使っている時 (テストなど) は、本物の履歴の引き継ぎ済みの印を付けない
        guard !defaults.bool(forKey: "legacyMigrated"), ProcessInfo.processInfo.environment["AICLIP_HOME"] == nil else { return }
        defaults.set(true, forKey: "legacyMigrated")
        let legacy = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".ai-clipboard")
        _ = try? store.importLegacyJSONL(legacy.appendingPathComponent("history.jsonl"))
        if let data = try? Data(contentsOf: legacy.appendingPathComponent("config.json")),
           let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
           let spec = obj["hotkey"] as? String, let combo = KeyCombo.parse(spec) {
            hotkey = combo
        }
    }
}

extension KeyCombo {
    /// "ctrl+cmd+v" のような試作版の書き方を読む。
    static func parse(_ spec: String) -> KeyCombo? {
        let letters = "asdfhgzxcv bqweryt123465=97-80]ou[ip lj'k;\\,/nm."
        var flags: NSEvent.ModifierFlags = []
        var key: UInt32?
        for part in spec.lowercased().split(separator: "+").map(String.init) {
            switch part {
            case "cmd", "command": flags.insert(.command)
            case "opt", "option", "alt": flags.insert(.option)
            case "ctrl", "control": flags.insert(.control)
            case "shift": flags.insert(.shift)
            case "space": key = 49
            default:
                // ANSI 配列のキーコードは letters の並び順と一致する (空白は欠番)
                if part.count == 1, let i = letters.firstIndex(of: Character(part)) {
                    key = UInt32(letters.distance(from: letters.startIndex, to: i))
                }
            }
        }
        guard let key else { return nil }
        let combo = KeyCombo(keyCode: key, modifiers: flags.rawValue)
        return combo.hasRequiredModifier ? combo : nil
    }
}
