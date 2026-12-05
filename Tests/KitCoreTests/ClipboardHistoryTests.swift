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
        let text = String(repeating: "Line 🗂️\n", count: 300)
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

    func testPinnedEntriesSurviveNewCopiesAndRecopyWithoutDuplicates() throws {
        var history = ClipboardHistory()
        let originalDate = Date(timeIntervalSince1970: 1)
        history.record("keep", at: originalDate)
        let id = try XCTUnwrap(history.entries.first?.id)
        XCTAssertTrue(history.togglePin(id: id))
        for i in 0..<20 { history.record("recent \(i)", at: originalDate.addingTimeInterval(Double(i + 1))) }
        XCTAssertEqual(history.entries.count, 11)
        XCTAssertEqual(history.entries.filter { !$0.isPinned }.count, 10)
        XCTAssertEqual(history.entries.first?.id, id)
        XCTAssertEqual(history.entries.first?.copiedAt, originalDate)
        history.record("keep", at: originalDate.addingTimeInterval(100))
        XCTAssertEqual(history.entries.filter { $0.text == "keep" }.count, 1)
        XCTAssertTrue(try XCTUnwrap(history.entries.first).isPinned)
        XCTAssertEqual(history.entries.first?.id, id)
        XCTAssertEqual(history.entries.filter { !$0.isPinned }.count, 10)
    }

    func testUnpinRetainsOldClipAndEvictsOldestOtherRecent() throws {
        var history = ClipboardHistory()
        let date = Date(timeIntervalSince1970: 1)
        history.record("old pinned", at: date)
        let id = try XCTUnwrap(history.entries.first?.id)
        history.togglePin(id: id)
        for i in 1...10 { history.record("recent \(i)", at: date.addingTimeInterval(Double(i))) }
        history.togglePin(id: id)
        XCTAssertEqual(history.entries.count, 10)
        XCTAssertFalse(history.entries.contains { $0.text == "recent 1" })
        XCTAssertEqual(history.entries.last?.id, id)
        XCTAssertEqual(history.entries.last?.copiedAt, date)
        XCTAssertTrue(history.entries.allSatisfy { !$0.isPinned })
        XCTAssertFalse(history.togglePin(id: UUID()))
    }

    func testPinRoundTripAndLoadPreservesTenRecentPlusAllPinned() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: folder) }
        let store = ClipboardStore(url: folder.appendingPathComponent("history.json"))
        var history = ClipboardHistory()
        for i in 0..<3 {
            history.record("pinned \(i)")
            history.togglePin(id: try XCTUnwrap(history.entries.first(where: { $0.text == "pinned \(i)" })?.id))
        }
        for i in 0..<12 { history.record("recent \(i)") }
        try store.save(history)
        let loaded = try store.load()
        XCTAssertEqual(loaded.entries, history.entries)
        XCTAssertEqual(loaded.entries.filter(\.isPinned).count, 3)
        XCTAssertEqual(loaded.entries.filter { !$0.isPinned }.count, 10)
    }

    func testLegacyHistoryLoadsWithoutLosingIDsDatesOrText() throws {
        struct LegacyEntry: Encodable { let id: UUID; let text: String; let copiedAt: Date }
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let store = ClipboardStore(url: folder.appendingPathComponent("history.json"))
        let old = (0..<10).map {
            LegacyEntry(id: UUID(), text: "legacy \($0) 🗂️\n", copiedAt: Date(timeIntervalSince1970: Double($0)))
        }
        try JSONEncoder().encode(old).write(to: store.url)
        var loaded = try store.load()
        XCTAssertEqual(loaded.entries.map(\.id), old.reversed().map(\.id))
        XCTAssertEqual(loaded.entries.map(\.text), old.reversed().map(\.text))
        XCTAssertEqual(loaded.entries.map(\.copiedAt), old.reversed().map(\.copiedAt))
        XCTAssertTrue(loaded.entries.allSatisfy { !$0.isPinned })
        loaded.togglePin(id: old[0].id)
        try store.save(loaded)
        XCTAssertEqual(try store.load().entries, loaded.entries)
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
