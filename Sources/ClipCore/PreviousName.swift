import Foundation

/// 以前の名前「aiclip」「Paste Proxy」「AI Clipboard」の時の保存先・設定・登録名。新しい方から並べる。
/// 改名後の初回起動で、履歴・設定・AI ツールへの登録を引き継ぐためだけに使う。
public enum PreviousName {
    /// 履歴の保存先 (~/Library/Application Support の下)
    public static let directoryNames = ["aiclip", "Paste Proxy", "AI Clipboard"]
    /// 設定 (UserDefaults) のドメイン = 以前のバンドル ID
    public static let defaultsDomains = ["com.aiclip.app", "com.pasteproxy.app", "com.aiclipboard.app"]
    /// AI ツールに登録した MCP サーバーの名前
    public static let serverNames = ["aiclip", "pasteproxy", "ai-clipboard"]
    /// 同梱していた CLI の名前。Claude Code のフックのコマンドに入っている
    public static let commandNames = ["aiclip"]
    /// 最初の試作 (Python 版) の保存先。ホームの下
    public static let prototypeDirectory = ".ai-clipboard"

    /// 以前の設定を、まだ値のないキーにだけ写す。新しい名前の時の値を優先する。
    /// 一度写したら印を付けて、二度目はしない。
    public static func copyDefaults(into defaults: UserDefaults, from domains: [String] = defaultsDomains) {
        guard !defaults.bool(forKey: "copiedPreviousDefaults") else { return }
        defaults.set(true, forKey: "copiedPreviousDefaults")
        for domain in domains {
            guard let previous = UserDefaults.standard.persistentDomain(forName: domain) else { continue }
            for (key, value) in previous where defaults.object(forKey: key) == nil {
                defaults.set(value, forKey: key)
            }
        }
    }

    /// 新しいフォルダがまだなければ、以前のフォルダのうち最も新しい名前のものをフォルダごと移す。
    static func moveDirectory(to directory: URL) {
        let fm = FileManager.default
        guard !fm.fileExists(atPath: directory.path) else { return }
        let parent = directory.deletingLastPathComponent()
        for name in directoryNames {
            let previous = parent.appendingPathComponent(name)
            if fm.fileExists(atPath: previous.path) {
                try? fm.moveItem(at: previous, to: directory)
                return
            }
        }
    }
}
