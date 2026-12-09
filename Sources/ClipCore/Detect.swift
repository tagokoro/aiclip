import Foundation

/// 内容から言語・種類・秘密情報らしさを推定する。
public enum Detect {
    public static let shellLanguages: Set<String> = ["bash", "sh", "zsh", "shell", "console", "fish", "powershell", "ps1", "cmd"]

    public static func kind(language: String) -> String {
        if shellLanguages.contains(language.lowercased()) { return "command" }
        return language.isEmpty ? "text" : "code"
    }

    private static let languagePatterns: [(String, String, NSRegularExpression.Options)] = [
        ("html", #"^\s*<(!doctype|html|div|span|p|a|body|head|script|style)\b"#, [.caseInsensitive]),
        ("sql", #"^\s*(select|insert|update|delete|create|alter|drop|with)\s"#, [.caseInsensitive]),
        ("python", #"^\s*(def |class |import |from \S+ import |print\(|if __name__)"#, []),
        ("javascript", #"^\s*(const |let |function |import .* from |export |console\.log)"#, []),
        ("bash", #"^\s*(\$ |sudo |cd |ls |cat |echo |export |mkdir |rm |mv |cp |chmod |chown |ssh |scp |rsync |git |gh |npm |npx |pnpm |yarn |bun |pip3? |uv |poetry |brew |docker |kubectl |helm |terraform |aws |gcloud |az |curl |wget |make |go |cargo |python3? |node |deno |claude |open |source |defaults |launchctl )"#, []),
    ]

    public static func language(of text: String) -> String {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if let first = trimmed.first, "[{".contains(first),
           (try? JSONSerialization.jsonObject(with: Data(trimmed.utf8))) != nil {
            return "json"
        }
        for (lang, pattern, options) in languagePatterns where Text.matches(text, pattern, options.union(.anchorsMatchLines)) {
            return lang
        }
        return ""
    }

    private static let secretPattern =
        #"(sk-[\w-]{20,}|sk-ant-[\w-]{20,}|ghp_\w{20,}|github_pat_\w{20,}|xox[bpas]-[\w-]{10,}|AKIA[0-9A-Z]{16}|-----BEGIN [A-Z ]*PRIVATE KEY|(password|passwd|secret|api[_-]?key|token)\s*[:=]\s*["']?[^\s"'<>{}$]{8,})"#

    /// API キーや秘密鍵、パスワードの直書きらしきものを含むか。`<YOUR_TOKEN>` のような置き換え用の文字列は対象外。
    public static func looksSecret(_ text: String) -> Bool {
        Text.matches(text, secretPattern, [.caseInsensitive])
    }

    public static func isURL(_ text: String) -> Bool {
        Text.matches(text.trimmingCharacters(in: .whitespacesAndNewlines), #"^https?://\S+$"#, [])
    }
}

/// 文字列処理の小物。
public enum Text {
    public static func matches(_ text: String, _ pattern: String, _ options: NSRegularExpression.Options) -> Bool {
        guard let re = try? NSRegularExpression(pattern: pattern, options: options) else { return false }
        return re.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)) != nil
    }

    public static func replacing(_ text: String, _ pattern: String, with template: String,
                                 _ options: NSRegularExpression.Options = []) -> String {
        guard let re = try? NSRegularExpression(pattern: pattern, options: options) else { return text }
        return re.stringByReplacingMatches(in: text, range: NSRange(text.startIndex..., in: text), withTemplate: template)
    }

    public static func firstLine(_ text: String, limit: Int = 60) -> String {
        let line = text.split(separator: "\n").map { $0.trimmingCharacters(in: .whitespaces) }.first { !$0.isEmpty } ?? ""
        if line.isEmpty { return String(localized: "(空)") }
        return truncate(line, limit)
    }

    public static func truncate(_ s: String, _ limit: Int) -> String {
        s.count <= limit ? s : String(s.prefix(limit - 1)) + "…"
    }

    /// 一覧やプレビューで読みやすいよう、説明は一文に揃える。
    public static let descriptionLimit = 80

    /// 文に分ける。区切りの記号は文の側に残す。
    public static func sentences(_ text: String) -> [String] {
        let flat = plain(text)
        guard let re = try? NSRegularExpression(pattern: #"[^。！？!?]+?(?:[。！？!?]+|\.(?=\s|$)|$)"#) else { return [flat] }
        return re.matches(in: flat, range: NSRange(flat.startIndex..., in: flat))
            .compactMap { Range($0.range, in: flat).map { flat[$0].trimmingCharacters(in: .whitespaces) } }
            .filter { !$0.isEmpty }
    }

    /// 最初の一文だけを残し、長ければ切り詰める。
    public static func oneSentence(_ text: String, limit: Int = descriptionLimit) -> String {
        truncate(sentences(text).first ?? "", limit)
    }

    /// Markdown の記号を落として1行にする。
    public static func plain(_ md: String) -> String {
        var s = replacing(md, "`([^`]*)`", with: "$1")
        s = replacing(s, #"\*\*([^*]*)\*\*"#, with: "$1")
        s = replacing(s, #"^\s*(#+|[-*+]|\d+\.)\s+"#, with: "", .anchorsMatchLines)
        s = replacing(s, #"\s+"#, with: " ")
        return s.trimmingCharacters(in: .whitespaces)
    }
}
