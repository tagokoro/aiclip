import Foundation

/// AI が説明を付けないもの (手でコピーしたもの) に付ける、一文の説明。
public enum Describe {
    public static func copied(_ text: String, app: String) -> String {
        let source = app.isEmpty ? "手動" : app
        if Detect.isURL(text) { return "\(source) でコピーした URL" }
        let language = Detect.language(of: text)
        let what: String
        switch language {
        case "": what = "テキスト"
        case "bash": what = "コマンド"
        default: what = "\(language) のコード"
        }
        let lines = text.split(separator: "\n", omittingEmptySubsequences: false).count
        return "\(source) でコピーした\(what)（\(lines)行）"
    }

    /// 手でコピーしたものの履歴項目を作る。
    public static func copiedItem(_ text: String, app: String) -> ClipItem {
        let language = Detect.language(of: text)
        return ClipItem(content: text, description: copied(text, app: app), language: language,
                        kind: language.isEmpty ? "text" : "", source: .watch)
    }
}
