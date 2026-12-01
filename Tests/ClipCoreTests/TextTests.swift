import XCTest
@testable import ClipCore

final class TextTests: XCTestCase {
    func testSentencesJapaneseAndEnglish() {
        XCTAssertEqual(Text.sentences("本番に反映します。先にバックアップを取ってください！"), ["本番に反映します。", "先にバックアップを取ってください！"])
        XCTAssertEqual(Text.sentences("Run this first. Then restart the app."), ["Run this first.", "Then restart the app."])
        XCTAssertEqual(Text.sentences("Open `config.json` and set v1.2 here:"), ["Open config.json and set v1.2 here:"])
    }

    func testOneSentenceKeepsFirstAndTruncates() {
        XCTAssertEqual(Text.oneSentence("使っていないイメージを消す。消したものは再取得が必要。"), "使っていないイメージを消す。")
        let long = String(repeating: "あ", count: 120) + "。"
        XCTAssertEqual(Text.oneSentence(long).count, Text.descriptionLimit)
        XCTAssertTrue(Text.oneSentence(long).hasSuffix("…"))
        XCTAssertEqual(Text.oneSentence(""), "")
    }
}

final class DetectTests: XCTestCase {
    func testLanguageGuess() {
        XCTAssertEqual(Detect.language(of: "kubectl get pods -n production"), "bash")
        XCTAssertEqual(Detect.language(of: "aws s3 ls"), "bash")
        XCTAssertEqual(Detect.language(of: "SELECT * FROM users;"), "sql")
        XCTAssertEqual(Detect.language(of: #"{"a": 1}"#), "json")
        XCTAssertEqual(Detect.language(of: "今日は晴れです"), "")
        XCTAssertEqual(Detect.language(of: "goal: ship it"), "") // "go " で始まらないものはコマンド扱いしない
    }
}
