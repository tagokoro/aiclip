import Foundation

/// Claude Code の Stop フック用。AI が save_to_clipboard を呼び忘れた時の補助として、
/// 回答のコードブロックのうち「ユーザーが手で持ち出すもの」だけを Guidelines と同じ基準で拾う。
/// 迷ったら保存しない (precision 優先)。
public enum HookExtractor {
    /// 最後のユーザー入力から後の、1ターン分の内容。
    public struct Turn {
        public var prompt = ""
        public var promptTime: Date?
        public var texts: [String] = []
        /// Write / Edit などでファイルに書いた中身
        public var written: [String] = []
        /// Bash で実行したコマンド
        public var executed: [String] = []
    }

    public struct Candidate: Equatable {
        public var content: String
        public var language: String
        public var title: String
        public var description: String
        public var destination: ClipItem.Destination
    }

    public enum Decision: Equatable {
        case save
        case skip(String)
    }

    // MARK: - 会話記録の読み取り

    public static func lastTurn(transcript: String) -> Turn {
        let entries = transcript.split(separator: "\n").compactMap {
            try? JSONSerialization.jsonObject(with: Data($0.utf8)) as? [String: Any]
        }
        guard let start = entries.lastIndex(where: isHumanPrompt) else { return Turn() }
        var turn = Turn()
        turn.prompt = texts(of: entries[start]).joined(separator: "\n")
        turn.promptTime = (entries[start]["timestamp"] as? String).flatMap(parseDate)
        for entry in entries[(start + 1)...] where entry["type"] as? String == "assistant" {
            turn.texts += texts(of: entry)
            for block in blocks(of: entry) where block["type"] as? String == "tool_use" {
                collectToolUse(name: block["name"] as? String ?? "", input: block["input"] as? [String: Any] ?? [:], into: &turn)
            }
        }
        return turn
    }

    static func collectToolUse(name: String, input: [String: Any], into turn: inout Turn) {
        switch name {
        case "Bash":
            if let c = input["command"] as? String { turn.executed.append(c) }
        case "Write":
            if let c = input["content"] as? String { turn.written.append(c) }
        case "Edit":
            if let c = input["new_string"] as? String { turn.written.append(c) }
        case "MultiEdit":
            for e in input["edits"] as? [[String: Any]] ?? [] {
                if let c = e["new_string"] as? String { turn.written.append(c) }
            }
        case "NotebookEdit":
            if let c = input["new_source"] as? String { turn.written.append(c) }
        default:
            break
        }
    }

    static func blocks(of entry: [String: Any]) -> [[String: Any]] {
        (entry["message"] as? [String: Any])?["content"] as? [[String: Any]] ?? []
    }

    static func texts(of entry: [String: Any]) -> [String] {
        if let s = (entry["message"] as? [String: Any])?["content"] as? String { return [s] }
        return blocks(of: entry).filter { $0["type"] as? String == "text" }.compactMap { $0["text"] as? String }
    }

    static func isHumanPrompt(_ entry: [String: Any]) -> Bool {
        guard entry["type"] as? String == "user", entry["isMeta"] as? Bool != true else { return false }
        if (entry["message"] as? [String: Any])?["content"] is String { return true }
        return blocks(of: entry).contains { $0["type"] as? String == "text" }
    }

    static func parseDate(_ s: String) -> Date? {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return f.date(from: s) ?? ISO8601DateFormatter().date(from: s)
    }

    // MARK: - 判定

    static let fence = try! NSRegularExpression(
        pattern: #"^(`{3,}|~{3,})[ \t]*([\w+#.-]*)[^\n]*\n(.*?)^\1[ \t]*$"#, options: [.anchorsMatchLines, .dotMatchesLineSeparators])

    /// 「貼る・実行する・追加する」などユーザーへの依頼を示す語
    static let handOffCue = #"(貼り付け|貼って|貼る|送る|ペースト|追加して|追記して|書き足して|実行して|実行してください|入力して|設定して|登録して|コピーして|送って|送信して|投稿して|使ってください|paste|run (this|the following|it)|add (this|the following|it)|put (this|it|the following)|insert|copy (this|the following)|execute|enter (this|the following)|send (this|the following))"#
    /// 例示・引用・出力を示す語
    static let illustrativeCue = #"(例えば|たとえば|例[:：]|のような|現在の|今の|既存の|元の|変更前|修正前|エラー|ログ|出力|結果|for example|e\.g\.|such as|currently|existing|original|before|output|error|log)"#
    static let neverLanguages: Set<String> = ["diff", "patch", "log", "output", "stacktrace", "traceback"]
    static let proseLanguages: Set<String> = ["", "text", "txt", "plaintext", "markdown", "md"]

    public static func candidates(in turn: Turn) -> [Candidate] {
        var out: [Candidate] = []
        for text in turn.texts {
            let ns = text as NSString
            var cursor = 0
            for m in fence.matches(in: text, range: NSRange(location: 0, length: ns.length)) {
                let language = ns.substring(with: m.range(at: 2)).lowercased()
                var body = ns.substring(with: m.range(at: 3))
                while body.hasSuffix("\n") { body.removeLast() }
                let before = context(ns.substring(with: NSRange(location: cursor, length: m.range.location - cursor)))
                    ?? context(ns.substring(to: m.range.location)) ?? ""
                cursor = m.range.location + m.range.length
                guard decide(body: body, language: language, before: before, turn: turn) == .save else { continue }
                let description = describe(before)
                out.append(Candidate(content: body, language: language, title: title(description: description, body: body),
                                     description: description, destination: destination(language: language, before: before)))
            }
        }
        return out
    }

    public static func decide(body: String, language: String, before: String, turn: Turn) -> Decision {
        let trimmed = body.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.count < 3 { return .skip("too short") }
        if Detect.looksSecret(body) { return .skip("secret") }
        if neverLanguages.contains(language) || looksLikeDiff(body) { return .skip("diff or log") }
        if alreadyWritten(body, turn) { return .skip("already written to a file") }
        if alreadyExecuted(body, turn) { return .skip("already executed") }

        let handOff = Text.matches(before, handOffCue, [.caseInsensitive])
        let illustrative = Text.matches(before, illustrativeCue, [.caseInsensitive])
        if Detect.shellLanguages.contains(language) {
            return illustrative && !handOff ? .skip("illustrative") : .save
        }
        if handOff { return .save }
        return .skip(proseLanguages.contains(language) ? "prose without hand-off cue" : "code without hand-off cue")
    }

    static func normalize(_ s: String) -> String {
        Text.replacing(s, #"\s+"#, with: " ").trimmingCharacters(in: .whitespaces)
    }

    static func alreadyWritten(_ body: String, _ turn: Turn) -> Bool {
        let b = normalize(body)
        return turn.written.contains { normalize($0).contains(b) }
    }

    /// 全体がそのまま実行済みか、各行がどれかの実行済みコマンドに含まれていれば実行済みとみなす。
    static func alreadyExecuted(_ body: String, _ turn: Turn) -> Bool {
        guard !turn.executed.isEmpty else { return false }
        let commands = turn.executed.map(normalize)
        let lines = body.split(separator: "\n")
            .map { normalize(String($0).replacingOccurrences(of: #"^\s*\$ "#, with: "", options: .regularExpression)) }
            .filter { !$0.isEmpty && !$0.hasPrefix("#") }
        return !lines.isEmpty && lines.allSatisfy { line in commands.contains { $0.contains(line) } }
    }

    static func looksLikeDiff(_ body: String) -> Bool {
        let lines = body.split(separator: "\n").filter { !$0.trimmingCharacters(in: .whitespaces).isEmpty }
        guard lines.count >= 2 else { return false }
        let marked = lines.filter { $0.hasPrefix("+") || $0.hasPrefix("-") || $0.hasPrefix("@@") }.count
        return Double(marked) / Double(lines.count) > 0.6
    }

    /// コードブロック直前の段落。
    static func context(_ before: String) -> String? {
        before.components(separatedBy: "\n\n").map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.last { !$0.isEmpty }
    }

    /// 直前の段落から説明にする一文を選ぶ。依頼 (「実行してください」など) を含む文を優先し、なければコード直前の文。
    static func describe(_ before: String) -> String {
        let sentences = Text.sentences(before)
        let chosen = sentences.first { Text.matches($0, handOffCue, [.caseInsensitive]) } ?? sentences.last ?? ""
        return Text.truncate(chosen, Text.descriptionLimit)
    }

    static func title(description: String, body: String) -> String {
        let sentence = description.components(separatedBy: CharacterSet(charactersIn: "。:：.!?！？")).first?
            .trimmingCharacters(in: .whitespaces) ?? ""
        return (4...50).contains(sentence.count) ? sentence : Text.firstLine(body)
    }

    static func destination(language: String, before: String) -> ClipItem.Destination {
        if Detect.shellLanguages.contains(language) { return .terminal }
        if Text.matches(before, #"(Slack|メール|メッセージ|チャット|PR|プルリク|issue|コミットメッセージ|message|email|e-mail)"#, [.caseInsensitive]) {
            return .chat
        }
        if Text.matches(before, #"(ブラウザ|コンソール|ダッシュボード|設定画面|DevTools|console|dashboard|browser)"#, [.caseInsensitive]) {
            return .browser
        }
        if Text.matches(before, #"(~/|\.json|\.ya?ml|\.toml|\.env|\.zshrc|\.bashrc|ファイル|file)"#, [.caseInsensitive]) {
            return .file
        }
        return .other
    }
}
