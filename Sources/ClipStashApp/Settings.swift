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
    @Published var watchRetentionHours: Int { didSet { defaults.set(watchRetentionHours, forKey: "watchRetentionHours") } }
    @Published var onboarded: Bool { didSet { defaults.set(onboarded, forKey: "onboarded") } }

    // ポップアップの表示
    @Published var pickerLimit: Int { didSet { defaults.set(pickerLimit, forKey: "pickerLimit") } }
    @Published var density: RowDensity { didSet { defaults.set(density.rawValue, forKey: "density") } }
    @Published var listInfo: ListInfo { didSet { defaults.set(listInfo.rawValue, forKey: "listInfo") } }
    @Published var appearance: Appearance { didSet { defaults.set(appearance.rawValue, forKey: "appearance") } }
    @Published var pickerPosition: PickerPosition { didSet { defaults.set(pickerPosition.rawValue, forKey: "pickerPosition") } }

    init() {
        defaults = Store.sharedDefaults
        PreviousName.copyDefaults(into: defaults)
        // 手でコピーしたものの記録は非推奨なので、既定はオフ
        defaults.register(defaults: ["watchEnabled": false, "maxItems": 500, "retentionDays": 0,
                                     "watchRetentionHours": Store.defaultWatchRetentionHours,
                                     "excludedApps": AppSettings.defaultExcludedApps, "pickerLimit": 100])
        hotkey = (defaults.data(forKey: "hotkey")).flatMap { try? JSONDecoder().decode(KeyCombo.self, from: $0) } ?? .default
        watchEnabled = defaults.bool(forKey: "watchEnabled")
        excludedApps = defaults.stringArray(forKey: "excludedApps") ?? AppSettings.defaultExcludedApps
        maxItems = defaults.integer(forKey: "maxItems")
        retentionDays = defaults.integer(forKey: "retentionDays")
        watchRetentionHours = defaults.integer(forKey: "watchRetentionHours")
        onboarded = defaults.bool(forKey: "onboarded")
        pickerLimit = defaults.integer(forKey: "pickerLimit")
        density = defaults.string(forKey: "density").flatMap(RowDensity.init) ?? .standard
        listInfo = defaults.string(forKey: "listInfo").flatMap(ListInfo.init) ?? .kind
        appearance = defaults.string(forKey: "appearance").flatMap(Appearance.init) ?? .system
        pickerPosition = defaults.string(forKey: "pickerPosition").flatMap(PickerPosition.init) ?? .caret    }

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

    /// 試作版の保存先 (PreviousName.prototypeDirectory) の config.json の hotkey と history.jsonl を取り込む。
    func migrateLegacy(into store: Store) {
        // CLIPSTASH_HOME で別の保存先を使っている時 (テストなど) は、本物の履歴の引き継ぎ済みの印を付けない
        guard !defaults.bool(forKey: "legacyMigrated"), ProcessInfo.processInfo.environment["CLIPSTASH_HOME"] == nil else { return }
        defaults.set(true, forKey: "legacyMigrated")
        let legacy = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(PreviousName.prototypeDirectory)
        _ = try? store.importLegacyJSONL(legacy.appendingPathComponent("history.jsonl"))
        if let data = try? Data(contentsOf: legacy.appendingPathComponent("config.json")),
           let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
           let spec = obj["hotkey"] as? String, let combo = KeyCombo.parse(spec) {
            hotkey = combo
        }
    }
}

/// ポップアップの行の詰め具合。
enum RowDensity: String {
    case standard, compact
}

/// ポップアップの閉じた行に出す情報。
enum ListInfo: String {
    case summary  // 説明だけ
    case kind     // 説明と、右端に種類
    case details  // 説明の下に、種類・行数・時刻・貼り付け先の行
}

/// 明るさ。アプリの画面すべてに効く。
enum Appearance: String {
    case system, light, dark

    var nsAppearance: NSAppearance? {
        switch self {
        case .system: return nil
        case .light: return NSAppearance(named: .aqua)
        case .dark: return NSAppearance(named: .darkAqua)
        }
    }
}

/// ポップアップを出す位置。
enum PickerPosition: String {
    case caret   // 文字入力位置のそば (わからなければマウスのそば)
    case mouse
    case center  // マウスがある画面の中央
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
