import Foundation

/// AI が説明を付けないもの (手でコピーしたもの) に付ける、一文の説明。
public enum Describe {
    public static func copied(_ text: String, app: String) -> String {
        let source = app.isEmpty ? String(localized: "手動") : app
        if Detect.isURL(text) { return String(localized: "\(source) でコピーした URL") }
        let language = Detect.language(of: text)
        let lines = text.split(separator: "\n", omittingEmptySubsequences: false).count
        // 訳しやすいよう、文を部品に分けずに種類ごとに書く
        switch language {
        case "": return String(localized: "\(source) でコピーしたテキスト（\(lines)行）")
        case "bash": return String(localized: "\(source) でコピーしたコマンド（\(lines)行）")
        default: return String(localized: "\(source) でコピーした\(language) のコード（\(lines)行）")
        }
    }

    /// 手でコピーしたものの履歴項目を作る。
    public static func copiedItem(_ text: String, app: String) -> ClipItem {
        let language = Detect.language(of: text)
        return ClipItem(content: text, description: copied(text, app: app), language: language,
                        kind: language.isEmpty ? "text" : "", source: .watch)
    }
}
