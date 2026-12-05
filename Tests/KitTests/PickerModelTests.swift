import Foundation
import KitCore
@testable import Kit
import XCTest

final class PickerModelTests: XCTestCase {
    func testSearchMatchesPinnedAndRecentAndResetsSelection() {
        let model = PickerModel()
        model.entries = [
            ClipboardEntry(text: "PINNED JSON", copiedAt: Date(), isPinned: true),
            ClipboardEntry(text: "recent json", copiedAt: Date()),
            ClipboardEntry(text: "other", copiedAt: Date())
        ]
        model.move(2)
        model.query = "json"
        XCTAssertEqual(model.results.map(\.text), ["PINNED JSON", "recent json"])
        XCTAssertEqual(model.selected, 0)
        model.query = "absent"
        model.openActions()
        XCTAssertEqual(model.mode, .list)
        XCTAssertTrue(model.results.isEmpty)
    }

    func testActionsAndPreviewKeepSameRowAndEscapeReturnsToList() throws {
        let model = PickerModel()
        model.entries = [ClipboardEntry(text: "other", copiedAt: Date()),
                         ClipboardEntry(text: #"{"a":1}"#, copiedAt: Date())]
        model.move(1)
        let original = try XCTUnwrap(model.selectedEntry)
        model.openActions()
        XCTAssertEqual(model.mode, .actions)
        XCTAssertFalse(model.focusSearch)
        model.move(1)
        XCTAssertEqual(model.action, 1)
        XCTAssertEqual(model.selectedEntry, original)
        model.previewJSON()
        XCTAssertEqual(model.mode, .preview("{\n  \"a\": 1\n}"))
        model.move(-1)
        XCTAssertEqual(model.selectedEntry, original)
        model.cancelAction()
        XCTAssertEqual(model.mode, .list)
        XCTAssertEqual(model.selectedEntry, original)
        XCTAssertTrue(model.focusSearch)
    }

    func testSelectionSurvivesPinAndUnpinMovementWhileFiltering() throws {
        var history = ClipboardHistory()
        history.record("match older", at: Date(timeIntervalSince1970: 1))
        history.record("match newer", at: Date(timeIntervalSince1970: 2))
        let model = PickerModel()
        model.entries = history.entries
        model.query = "match"
        model.move(1)
        let id = try XCTUnwrap(model.selectedEntry?.id)
        history.togglePin(id: id)
        model.refresh(history.entries, keeping: id)
        XCTAssertEqual(model.selected, 0)
        XCTAssertEqual(model.selectedEntry?.id, id)
        XCTAssertEqual(model.mode, .list)
        history.togglePin(id: id)
        model.refresh(history.entries, keeping: id)
        XCTAssertEqual(model.selected, 1)
        XCTAssertEqual(model.selectedEntry?.id, id)
        XCTAssertEqual(model.query, "match")
    }

    func testInvalidJSONKeepsOriginalAndSelectionWithError() {
        let model = PickerModel()
        model.entries = [ClipboardEntry(text: #"{"a":1,}"#, copiedAt: Date())]
        let original = model.entries
        model.openActions()
        model.previewJSON()
        XCTAssertEqual(model.mode, .list)
        XCTAssertEqual(model.entries, original)
        XCTAssertEqual(model.selected, 0)
        XCTAssertTrue(model.focusSearch)
        XCTAssertFalse(model.formatError?.isEmpty ?? true)
        model.cancelAction()
        XCTAssertEqual(model.formatError, nil)
    }

}
