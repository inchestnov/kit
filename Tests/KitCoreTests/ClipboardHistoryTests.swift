import Foundation
import KitCore
import XCTest

final class ClipboardHistoryTests: XCTestCase {
    func testCapsAndOrdersHistoryAndRecopyPromotesWithoutDuplicate() {
        var history = ClipboardHistory()
        let date = Date(timeIntervalSince1970: 100)
        for i in 0..<12 { history.record("item \(i)", at: date.addingTimeInterval(Double(i))) }
        XCTAssertEqual(history.entries.map(\.text), (2...11).reversed().map { "item \($0)" })
        let oldID = history.entries.last?.id
        history.record("item 2", at: date.addingTimeInterval(20))
        XCTAssertEqual(history.entries.count, 10)
        XCTAssertEqual(history.entries.first?.id, oldID)
        XCTAssertEqual(history.entries.first?.text, "item 2")
        XCTAssertEqual(history.entries.first?.copiedAt, date.addingTimeInterval(20))
    }

    func testRoundTripPreservesDatesUnicodeAndFullText() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: folder) }
        let store = ClipboardStore(url: folder.appendingPathComponent("history.json"))
        XCTAssertTrue(try store.load().entries.isEmpty)
        var history = ClipboardHistory()
        let text = String(repeating: "Строка 🗂️\n", count: 300)
        history.record(text, at: Date(timeIntervalSince1970: 123))
        try store.save(history)
        XCTAssertEqual(try store.load().entries, history.entries)
        let attrs = try FileManager.default.attributesOfItem(atPath: store.url.path)
        XCTAssertEqual((attrs[.posixPermissions] as? NSNumber)?.intValue, 0o600)
    }

    func testInvalidHistoryIsNotTreatedAsEmpty() throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: url) }
        try Data("invalid".utf8).write(to: url)
        XCTAssertThrowsError(try ClipboardStore(url: url).load())
        XCTAssertEqual(try Data(contentsOf: url), Data("invalid".utf8))
    }

    func testPrivacyFlagsAndRecognizableSecrets() {
        XCTAssertFalse(ClipboardPrivacy.accepts(types: ["public.utf8-plain-text", "org.nspasteboard.ConcealedType"]))
        XCTAssertFalse(ClipboardPrivacy.accepts(types: ["org.nspasteboard.TransientType"]))
        XCTAssertTrue(ClipboardPrivacy.accepts(types: ["public.utf8-plain-text"]))
        XCTAssertFalse(ClipboardPrivacy.accepts(text: "-----BEGIN OPENSSH PRIVATE KEY-----"))
        XCTAssertFalse(ClipboardPrivacy.accepts(text: "password=not-for-history"))
        XCTAssertFalse(ClipboardPrivacy.accepts(text: "use ghp_123456789012345678901234567890 today"))
        XCTAssertTrue(ClipboardPrivacy.accepts(text: "ordinary text\nfrom a document"))
    }
}
