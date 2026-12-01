import AppKit
import ClipCore

/// 一覧・ポップアップ・履歴ウィンドウで共通の表示用の値。
extension ClipItem {
    /// 一覧に出す一文。説明がなければ題。
    var summary: String { description.isEmpty ? title : description }

    var kindLabel: String {
        if !language.isEmpty { return language }
        return ["code": "コード", "command": "コマンド", "text": "文章", "answer": "回答全文"][kind] ?? "文章"
    }

    var isProse: Bool { kind == "text" || kind == "answer" }

    var lineCount: Int { content.split(separator: "\n", omittingEmptySubsequences: false).count }

    var symbolName: String {
        switch destination {
        case .terminal: return "terminal"
        case .file: return "doc.text"
        case .browser: return "globe"
        case .app: return "macwindow"
        case .chat: return "bubble.left"
        case .other, nil: return kind == "command" ? "terminal" : "doc.on.clipboard"
        }
    }

    var destinationLabel: String {
        if !destinationDetail.isEmpty { return destinationDetail }
        switch destination {
        case .terminal: return "ターミナル"
        case .file: return "ファイル"
        case .browser: return "ブラウザ"
        case .app: return "アプリ"
        case .chat: return "メッセージ"
        case .other, nil: return ""
        }
    }

    /// 種類 · 行数 · いつ · 貼り付け先 · 手順 · AI が説明
    var metaLine: String {
        var parts = [kindLabel, "\(lineCount)行", ago(createdAt)]
        if !destinationLabel.isEmpty { parts.append("→ " + destinationLabel) }
        if !step.isEmpty { parts.append("手順 " + step) }
        if risk == .modifies { parts.append("変更を伴う") }
        if source == .mcp { parts.append("AI が説明") } else if source == .hook { parts.append("自動抽出") }
        return parts.joined(separator: " · ")
    }

    /// 中身。置き換えが必要な箇所を色付けする。
    func attributedContent(font: NSFont, maxLines: Int? = nil) -> NSAttributedString {
        var text = content
        if let maxLines {
            let lines = content.split(separator: "\n", omittingEmptySubsequences: false)
            if lines.count > maxLines {
                text = lines.prefix(maxLines).joined(separator: "\n") + "\n… 他 \(lines.count - maxLines) 行"
            }
        }
        let out = NSMutableAttributedString(string: text, attributes: [.font: font, .foregroundColor: NSColor.labelColor])
        let ns = text as NSString
        for placeholder in placeholders where !placeholder.isEmpty {
            var range = ns.range(of: placeholder)
            while range.location != NSNotFound {
                out.addAttributes([.backgroundColor: NSColor.systemOrange.withAlphaComponent(0.3)], range: range)
                let next = range.location + range.length
                range = ns.range(of: placeholder, range: NSRange(location: next, length: ns.length - next))
            }
        }
        return out
    }
}

func ago(_ date: Date) -> String {
    let s = Date().timeIntervalSince(date)
    if s < 60 { return "たった今" }
    if s < 3600 { return "\(Int(s / 60))分前" }
    if s < 86400 { return "\(Int(s / 3600))時間前" }
    let f = DateFormatter()
    f.dateFormat = "M/d HH:mm"
    return f.string(from: date)
}

/// アプリ自身が書き込んだことを示す型。監視はこれが付いたコピーを記録しない。
let internalPasteboardType = NSPasteboard.PasteboardType("com.aiclipboard.internal")

func copyToPasteboard(_ text: String) {
    let pb = NSPasteboard.general
    pb.clearContents()
    pb.declareTypes([.string, internalPasteboardType], owner: nil)
    pb.setString(text, forType: .string)
    pb.setString("1", forType: internalPasteboardType)
}
