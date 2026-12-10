import Foundation

/// stdio で動く最小限の MCP サーバー (JSON-RPC 2.0、1行1メッセージ)。
/// 公式 Swift SDK は Swift 6.1 以上が必要なため自前で実装している。
public final class MCPServer {
    public static let version = "0.1.0"
    static let supportedProtocols = ["2025-06-18", "2025-03-26", "2024-11-05"]

    let store: Store
    let copy: (String) -> Bool

    /// `copy` はシステムのクリップボードに入れる処理。テストでは差し替える。
    public init(store: Store, copy: @escaping (String) -> Bool) {
        self.store = store
        self.copy = copy
    }

    public func run() {
        while let line = readLine(strippingNewline: true) {
            guard !line.trimmingCharacters(in: .whitespaces).isEmpty, let response = handle(line: line) else { continue }
            FileHandle.standardOutput.write(Data((response + "\n").utf8))
        }
    }

    /// 1行分のリクエストを処理し、返す行を返す。通知 (id なし) には nil。
    public func handle(line: String) -> String? {
        guard let data = line.data(using: .utf8),
              let req = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            return encode(["jsonrpc": "2.0", "id": NSNull(), "error": ["code": -32700, "message": "parse error"]])
        }
        guard let id = req["id"] else { return nil }
        var resp: [String: Any] = ["jsonrpc": "2.0", "id": id]
        do {
            resp["result"] = try dispatch(method: req["method"] as? String ?? "", params: req["params"] as? [String: Any] ?? [:])
        } catch let e as RPCError {
            resp["error"] = ["code": e.code, "message": e.message]
        } catch {
            resp["error"] = ["code": -32603, "message": "\(error)"]
        }
        return encode(resp)
    }

    struct RPCError: Error {
        let code: Int
        let message: String
    }

    func dispatch(method: String, params: [String: Any]) throws -> Any {
        switch method {
        case "initialize":
            let requested = params["protocolVersion"] as? String ?? ""
            return [
                "protocolVersion": MCPServer.supportedProtocols.contains(requested) ? requested : MCPServer.supportedProtocols[0],
                "capabilities": ["tools": [String: Any]()],
                "serverInfo": ["name": Integrations.serverName, "version": MCPServer.version],
                "instructions": Guidelines.instructions,
            ]
        case "ping":
            return [String: Any]()
        case "tools/list":
            return ["tools": [MCPServer.saveTool, MCPServer.listTool]]
        case "tools/call":
            let args = params["arguments"] as? [String: Any] ?? [:]
            switch params["name"] as? String {
            case "save_to_clipboard": return try save(args)
            case "list_clipboard": return try list(args)
            default: throw RPCError(code: -32602, message: "unknown tool: \(params["name"] ?? "")")
            }
        default:
            throw RPCError(code: -32601, message: "method not found: \(method)")
        }
    }

    // MARK: - ツール

    static let saveTool: [String: Any] = [
        "name": "save_to_clipboard",
        "description": Guidelines.toolDescription,
        "inputSchema": [
            "type": "object",
            "properties": [
                "content": ["type": "string", "description": "Exactly what to paste, ready to use."],
                "title": ["type": "string", "description": "Short label for the list, in the user's language."],
                "description": ["type": "string", "description":
                    "ONE short sentence in the user's language: what it is (and where it goes if not obvious). Only the first sentence is kept."],
                "destination": ["type": "string", "enum": ClipItem.Destination.allCases.map(\.rawValue),
                                "description": "Where the user pastes it."],
                "destination_detail": ["type": "string", "description": "Specific place, e.g. 'GitHub > Settings > Secrets' or 'production server shell'."],
                "risk": ["type": "string", "enum": ClipItem.Risk.allCases.map(\.rawValue),
                         "description": "destructive = deletes data or hard to undo; modifies = changes state; safe = read-only or harmless."],
                "placeholders": ["type": "array", "items": ["type": "string"], "description": "Values the user must replace, e.g. ['<PROJECT_ID>']."],
                "step": ["type": "string", "description": "Position in a multi-step procedure, e.g. '2/3'."],
                "copy_now": ["type": "boolean", "description": "Also put it on the system clipboard now. Only for the one item the user will use next."],
                "language": ["type": "string", "description": "Code language (bash, sql, yaml, ...). Empty for prose."],
            ],
            "required": ["content", "title", "description", "destination"],
        ],
        "annotations": ["title": "Save to ClipStash", "readOnlyHint": false, "destructiveHint": false,
                        "idempotentHint": true, "openWorldHint": false],
    ]

    static let listTool: [String: Any] = [
        "name": "list_clipboard",
        "description": "List recent items saved from AI replies in the user's ClipStash history (title and description).",
        "inputSchema": ["type": "object", "properties": ["limit": ["type": "integer", "default": 10]]],
        "annotations": ["title": "List ClipStash", "readOnlyHint": true],
    ]

    func save(_ args: [String: Any]) throws -> Any {
        guard let content = args["content"] as? String, !content.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            return toolResult("content is required.", isError: true)
        }
        if Detect.looksSecret(content) {
            return toolResult("Not saved: the content looks like it contains a secret. Replace it with a placeholder such as <API_KEY>.",
                              isError: true)
        }
        let language = args["language"] as? String ?? ""
        let destination = ClipItem.Destination(rawValue: args["destination"] as? String ?? "")
        let item = ClipItem(
            content: content, title: args["title"] as? String ?? "",
            description: Text.oneSentence(args["description"] as? String ?? ""),
            language: language, kind: destination == .terminal && language.isEmpty ? "command" : "", source: .mcp,
            destination: destination, destinationDetail: args["destination_detail"] as? String ?? "",
            risk: ClipItem.Risk(rawValue: args["risk"] as? String ?? ""),
            placeholders: args["placeholders"] as? [String] ?? [], step: args["step"] as? String ?? "")
        let saved = try store.add(item)
        let copied = (args["copy_now"] as? Bool ?? false) && copy(content)
        return toolResult("Saved \"\(saved.title)\" to ClipStash" + (copied ? " and copied it to the clipboard." : "."))
    }

    /// AI の回答から保存したもの (MCP・フック) だけを返す。手でコピーしたものは題が中身の先頭行なので、AI に渡さない。
    func list(_ args: [String: Any]) throws -> Any {
        let items = try store.items(limit: args["limit"] as? Int ?? 10, sources: ClipItem.Source.fromAI)
        let text = items.enumerated().map { "\($0.offset + 1). \($0.element.title) — \($0.element.description)" }.joined(separator: "\n")
        return toolResult(text.isEmpty ? "(empty)" : text)
    }

    func toolResult(_ text: String, isError: Bool = false) -> [String: Any] {
        ["content": [["type": "text", "text": text]], "isError": isError]
    }

    func encode(_ obj: [String: Any]) -> String {
        let data = (try? JSONSerialization.data(withJSONObject: obj, options: [.withoutEscapingSlashes])) ?? Data()
        return String(data: data, encoding: .utf8) ?? "{}"
    }
}
