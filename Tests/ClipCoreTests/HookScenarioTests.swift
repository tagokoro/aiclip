import XCTest
@testable import ClipCore

/// Scenarios/hook.json の各シナリオから Claude Code の会話記録を組み立て、フックが拾うものを確かめる。
final class HookScenarioTests: XCTestCase {
    struct Scenario: Decodable {
        struct Step: Decodable {
            var text: String?
            var tool: String?
            var input: AnyJSON?
        }
        var name: String
        var history: [String]?
        var prompt: String
        var turn: [Step]
        var save: [String]?
        var skip: [String]?
        /// 保存されるもの (1件) の説明として期待する一文
        var description: String?
    }

    func testScenarios() throws {
        let url = try XCTUnwrap(Bundle.module.url(forResource: "Scenarios/hook", withExtension: "json"))
        let scenarios = try JSONDecoder().decode([Scenario].self, from: Data(contentsOf: url))
        var (tp, fp, fn) = (0, 0, 0)
        for s in scenarios {
            let candidates = HookExtractor.candidates(in: HookExtractor.lastTurn(transcript: transcript(for: s)))
            let expected = s.save ?? []
            for e in expected {
                let hits = candidates.filter { $0.content.contains(e) }.count
                if hits == 1 { tp += 1 } else { fn += 1 }
                XCTAssertEqual(hits, 1, "[\(s.name)] 保存されるべき「\(e)」が \(hits) 件")
            }
            for c in candidates where !expected.contains(where: { c.content.contains($0) }) {
                fp += 1
                XCTFail("[\(s.name)] 保存すべきでないものを保存: \(c.content)")
            }
            for n in s.skip ?? [] {
                XCTAssertFalse(candidates.contains { $0.content.contains(n) }, "[\(s.name)] 「\(n)」は保存しないはず")
            }
            if let d = s.description {
                XCTAssertEqual(candidates.first?.description, d, "[\(s.name)] 説明")
            }
            for c in candidates {
                XCTAssertLessThanOrEqual(Text.sentences(c.description).count, 1, "[\(s.name)] 説明が一文でない: \(c.description)")
            }
        }
        let precision = tp + fp == 0 ? 1 : Double(tp) / Double(tp + fp)
        let recall = tp + fn == 0 ? 1 : Double(tp) / Double(tp + fn)
        print(String(format: "hook scenarios: %d 件, precision %.2f, recall %.2f", scenarios.count, precision, recall))
        XCTAssertGreaterThanOrEqual(precision, 0.9)
        XCTAssertGreaterThanOrEqual(recall, 0.8)
    }

    func testSkipReasons() {
        let turn = HookExtractor.Turn(executed: ["npm test"])
        XCTAssertEqual(HookExtractor.decide(body: "npm test", language: "bash", before: "実行しました", turn: turn), .skip("already executed"))
        XCTAssertEqual(HookExtractor.decide(body: "x = 1", language: "python", before: "", turn: turn), .skip("code without hand-off cue"))
        XCTAssertEqual(HookExtractor.decide(body: "brew install jq", language: "bash", before: "", turn: turn), .save)
    }

    func testDestination() {
        let turn = HookExtractor.candidates(in: HookExtractor.Turn(texts: [
            "Slack に貼り付けてください。\n\n```text\nリリースしました\n```\n\n実行してください。\n\n```bash\nmake deploy\n```",
        ]))
        XCTAssertEqual(turn.map(\.destination), [.chat, .terminal])
    }

    // MARK: - 会話記録の組み立て

    func transcript(for s: Scenario) -> String {
        var lines: [[String: Any]] = []
        func user(_ content: Any, time: String) {
            lines.append(["type": "user", "timestamp": time, "message": ["role": "user", "content": content]])
        }
        func assistant(_ blocks: [[String: Any]]) {
            lines.append(["type": "assistant", "message": ["role": "assistant", "content": blocks]])
        }
        for h in s.history ?? [] {
            user("前の質問", time: "2026-12-01T09:00:00.000Z")
            assistant([["type": "text", "text": h]])
        }
        user(s.prompt, time: "2026-12-01T10:00:00.000Z")
        for (i, step) in s.turn.enumerated() {
            if let text = step.text {
                assistant([["type": "text", "text": text]])
            } else if let tool = step.tool {
                let id = "toolu_\(i)"
                assistant([["type": "tool_use", "id": id, "name": tool, "input": step.input?.value ?? [:]]])
                user([["type": "tool_result", "tool_use_id": id, "content": "ok"]], time: "2026-12-01T10:00:01.000Z")
            }
        }
        return lines.map { String(data: try! JSONSerialization.data(withJSONObject: $0), encoding: .utf8)! }.joined(separator: "\n")
    }
}

/// 任意の JSON をそのまま受け取るための型。
struct AnyJSON: Decodable {
    let value: Any

    init(from decoder: Decoder) throws {
        let c = try decoder.singleValueContainer()
        if let v = try? c.decode([String: AnyJSON].self) { value = v.mapValues(\.value) }
        else if let v = try? c.decode([AnyJSON].self) { value = v.map(\.value) }
        else if let v = try? c.decode(String.self) { value = v }
        else if let v = try? c.decode(Double.self) { value = v }
        else if let v = try? c.decode(Bool.self) { value = v }
        else { value = NSNull() }
    }
}
