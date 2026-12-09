import AppKit
import ClipCore

/// 一覧・ポップアップ・履歴ウィンドウで共通の表示用の値。
extension ClipItem {
    /// 一覧に出す一文。説明がなければ題。
    var summary: String { description.isEmpty ? title : description }

    var kindLabel: String {
        if !language.isEmpty { return language }
        switch kind {
        case "code": return String(localized: "コード")
        case "command": return String(localized: "コマンド")
        case "answer": return String(localized: "回答全文")
        default: return String(localized: "文章")
        }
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
        case .terminal: return String(localized: "ターミナル")
        case .file: return String(localized: "ファイル")
        case .browser: return String(localized: "ブラウザ")
        case .app: return String(localized: "アプリ")
        case .chat: return String(localized: "メッセージ")
        case .other, nil: return ""
        }
    }

    /// 種類 · 行数 · 追加した時刻 · 貼り付け先 · 手順 · AI が説明
    var metaLine: String {
        var parts = [kindLabel, String(localized: "\(lineCount)行"), addedAt(createdAt)]
        if !destinationLabel.isEmpty { parts.append("→ " + destinationLabel) }
        if !step.isEmpty { parts.append(String(localized: "手順 \(step)")) }
        if risk == .modifies { parts.append(String(localized: "変更を伴う")) }
        if source == .mcp { parts.append(String(localized: "AI が説明")) } else if source == .hook { parts.append(String(localized: "自動抽出")) }
        return parts.joined(separator: " · ")
    }

    /// 中身。置き換えが必要な箇所を色付けする。
    func attributedContent(font: NSFont, maxLines: Int? = nil) -> NSAttributedString {
        var text = content
        if let maxLines {
            let lines = content.split(separator: "\n", omittingEmptySubsequences: false)
            if lines.count > maxLines {
                text = lines.prefix(maxLines).joined(separator: "\n") + "\n" + String(localized: "… 他 \(lines.count - maxLines) 行")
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

/// 追加した時刻。1日以内は「3分前（14:05）」、それより前は「12/1 14:05」、去年以前は年も付ける。
func addedAt(_ date: Date) -> String {
    let s = Date().timeIntervalSince(date)
    let f = DateFormatter()
    if s < 86400 {
        f.setLocalizedDateFormatFromTemplate("HHmm")
        return String(localized: "\(ago(s))（\(f.string(from: date))）", comment: "相対的な時刻（時:分）")
    }
    let sameYear = Calendar.current.isDate(date, equalTo: Date(), toGranularity: .year)
    f.setLocalizedDateFormatFromTemplate(sameYear ? "MdHHmm" : "yMdHHmm")
    return f.string(from: date)
}

/// 履歴ウィンドウの詳細に出す、秒までの日時。
func addedAtFull(_ date: Date) -> String {
    let f = DateFormatter()
    f.dateStyle = .medium
    f.timeStyle = .medium
    return f.string(from: date)
}

private func ago(_ s: TimeInterval) -> String {
    if s < 60 { return String(localized: "たった今") }
    if s < 3600 { return String(localized: "\(Int(s / 60))分前") }
    return String(localized: "\(Int(s / 3600))時間前")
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
