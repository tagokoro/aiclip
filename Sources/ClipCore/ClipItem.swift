import Foundation

/// 履歴の1項目。MCP・フック・クリップボード監視のどれから来ても同じ形で保存する。
public struct ClipItem: Codable, Equatable, Identifiable {
    public enum Source: String, Codable {
        case mcp, hook, watch, imported
        /// AI の回答から保存したもの。手でコピーしたものは、AI が読める場所 (MCP・CLI) に出さない時にこれで絞る。
        public static let fromAI: [Source] = [.mcp, .hook]
    }
    public enum Destination: String, Codable, CaseIterable { case terminal, file, browser, app, chat, other }
    public enum Risk: String, Codable, CaseIterable { case safe, modifies, destructive }

    public var id: String
    public var createdAt: Date
    public var title: String
    public var description: String
    public var content: String
    public var language: String
    public var kind: String
    public var source: Source
    public var prompt: String
    public var destination: Destination?
    public var destinationDetail: String
    public var risk: Risk?
    public var placeholders: [String]
    public var step: String
    public var pinned: Bool
    public var hash: String

    public init(content: String, title: String = "", description: String = "", language: String = "",
                kind: String = "", source: Source, prompt: String = "", destination: Destination? = nil,
                destinationDetail: String = "", risk: Risk? = nil, placeholders: [String] = [], step: String = "",
                pinned: Bool = false, createdAt: Date = Date()) {
        let hash = ClipItem.hash(of: content)
        self.id = "\(Int(createdAt.timeIntervalSince1970 * 1000))-\(hash.prefix(6))"
        self.createdAt = createdAt
        self.title = title.isEmpty ? Text.firstLine(content) : title
        self.description = description
        self.content = content
        self.language = language
        self.kind = kind.isEmpty ? Detect.kind(language: language) : kind
        self.source = source
        self.prompt = prompt
        self.destination = destination
        self.destinationDetail = destinationDetail
        self.risk = risk
        self.placeholders = placeholders
        self.step = step
        self.pinned = pinned
        self.hash = hash
    }

    /// 前後の空白を無視した内容のハッシュ。重複の判定に使う。
    public static func hash(of content: String) -> String {
        FNV.hex(content.trimmingCharacters(in: .whitespacesAndNewlines))
    }
}

/// 依存を増やさないための 64bit FNV-1a。暗号用途ではなく重複判定だけに使う。
enum FNV {
    static func hex(_ s: String) -> String {
        var h: UInt64 = 0xcbf2_9ce4_8422_2325
        for b in s.utf8 {
            h ^= UInt64(b)
            h &*= 0x100_0000_01b3
        }
        return String(format: "%016llx", h)
    }
}
