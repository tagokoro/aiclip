import XCTest
@testable import ClipCore

final class PreviousNameTests: XCTestCase {
    func testMovesNewestPreviousHistoryFolderOnce() throws {
        let fm = FileManager.default
        let root = fm.temporaryDirectory.appendingPathComponent("clipstash-rename-\(UUID().uuidString)")
        defer { try? fm.removeItem(at: root) }
        let newest = root.appendingPathComponent("aiclip"), oldest = root.appendingPathComponent("Paste Proxy")
        for (folder, text) in [(newest, "newest"), (oldest, "oldest")] {
            try fm.createDirectory(at: folder, withIntermediateDirectories: true)
            try Data(text.utf8).write(to: folder.appendingPathComponent("history.sqlite"))
        }

        let current = root.appendingPathComponent("ClipStash")
        PreviousName.moveDirectory(to: current)
        XCTAssertEqual(try String(contentsOf: current.appendingPathComponent("history.sqlite")), "newest")
        XCTAssertFalse(fm.fileExists(atPath: newest.path))

        // 新しいフォルダがあれば、以前のフォルダが残っていても触らない
        PreviousName.moveDirectory(to: current)
        XCTAssertTrue(fm.fileExists(atPath: oldest.path))
        XCTAssertEqual(try String(contentsOf: current.appendingPathComponent("history.sqlite")), "newest")
    }

    func testMovesOldestFolderWhenItIsTheOnlyOne() throws {
        let fm = FileManager.default
        let root = fm.temporaryDirectory.appendingPathComponent("clipstash-rename-\(UUID().uuidString)")
        defer { try? fm.removeItem(at: root) }
        let oldest = root.appendingPathComponent("AI Clipboard")
        try fm.createDirectory(at: oldest, withIntermediateDirectories: true)

        let current = root.appendingPathComponent("ClipStash")
        PreviousName.moveDirectory(to: current)
        XCTAssertTrue(fm.fileExists(atPath: current.path))
        XCTAssertFalse(fm.fileExists(atPath: oldest.path))
    }

    func testCopiesPreviousSettingsWithoutOverwriting() throws {
        let newerDomain = "clipstash-test-newer-\(UUID().uuidString)"
        let olderDomain = "clipstash-test-older-\(UUID().uuidString)"
        let currentDomain = "clipstash-test-current-\(UUID().uuidString)"
        defer {
            [newerDomain, olderDomain, currentDomain].forEach { UserDefaults.standard.removePersistentDomain(forName: $0) }
        }
        UserDefaults.standard.setPersistentDomain(["maxItems": 200, "pickerLimit": 50], forName: newerDomain)
        UserDefaults.standard.setPersistentDomain(["maxItems": 100, "pickerLimit": 20, "onboarded": true], forName: olderDomain)
        let current = try XCTUnwrap(UserDefaults(suiteName: currentDomain))
        current.set(300, forKey: "maxItems")

        PreviousName.copyDefaults(into: current, from: [newerDomain, olderDomain])
        XCTAssertEqual(current.integer(forKey: "maxItems"), 300) // 今の名前の値はそのまま
        XCTAssertEqual(current.integer(forKey: "pickerLimit"), 50) // 新しい方の以前の名前を優先
        XCTAssertTrue(current.bool(forKey: "onboarded"))

        // 二度目は写さない
        current.removeObject(forKey: "onboarded")
        PreviousName.copyDefaults(into: current, from: [newerDomain, olderDomain])
        XCTAssertFalse(current.bool(forKey: "onboarded"))
    }
}
