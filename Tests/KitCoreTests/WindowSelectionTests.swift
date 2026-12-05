import Foundation
#if canImport(CoreGraphics)
import CoreGraphics
#endif
import XCTest
@testable import KitCore

final class WindowSelectionTests: XCTestCase {
    private let windows = [
        WindowChoice(id: 1, title: "README", application: "GoLand", display: 11),
        WindowChoice(id: 2, title: "Café API", application: "Safari", display: 11),
        WindowChoice(id: 3, title: "Диаграмма", application: "Preview", display: 13),
        WindowChoice(id: 4, title: "Café API", application: "Safari", display: 13),
        WindowChoice(id: 5, title: "Untitled Window", application: "TextEdit", display: nil)
    ]

    func testInitialSelectionPrefersAnotherWindowOnCurrentDisplay() {
        let list = WindowSelection(windows: windows, displays: [11, 12, 13],
                                   preferredDisplay: 11, currentWindow: 1)
        XCTAssertEqual(list.selectedID, 2)
        XCTAssertEqual(WindowSelection(windows: Array(windows.prefix(1)), displays: [11],
                                       currentWindow: 1).selectedID, 1)
        XCTAssertEqual(WindowSelection(windows: windows, displays: [11, 13], preferredDisplay: 13,
                                       reverse: true).selectedID, 4)
    }

    func testTokenSearchSpansTitleAndApplicationAndKeepsDistinctWindows() {
        var list = WindowSelection(windows: windows, displays: [11, 13], preferredDisplay: 11)
        list.filter(" SAFARI  cafe ")
        XCTAssertEqual(list.matches.map(\.id), [2, 4])
        XCTAssertEqual(list.selectedID, 2)
        list.move(1)
        list.filter("api")
        XCTAssertEqual(list.selectedID, 4)
        list.filter("диаг")
        XCTAssertEqual(list.selectedID, 3)
        list.filter("nothing")
        XCTAssertNil(list.selectedID)
        list.move(1)
        XCTAssertNil(list.selectedID)
        list.filter("  ")
        XCTAssertEqual(list.matches, windows)
        XCTAssertEqual(list.selectedID, 1)
    }

    func testArrowNavigationWrapsAndDisplayNavigationSkipsEmptyDisplays() {
        var list = WindowSelection(windows: windows, displays: [11, 12, 13], preferredDisplay: 11)
        list.move(-1)
        XCTAssertEqual(list.selectedID, 5)
        list.move(1)
        XCTAssertEqual(list.selectedID, 1)
        list.moveDisplay(1)
        XCTAssertEqual(list.selectedID, 3)
        list.moveDisplay(1)
        XCTAssertEqual(list.selectedID, 3)
        list.moveDisplay(-1)
        XCTAssertEqual(list.selectedID, 1)
        list.filter("safari")
        list.moveDisplay(1)
        XCTAssertEqual(list.selectedID, 4)
    }

    func testBoundsUseLargestIntersectionAndHandleOffscreenWindows() {
        let left = CGRect(x: -100, y: 0, width: 100, height: 100)
        let right = CGRect(x: 0, y: 0, width: 100, height: 100)
        let above = CGRect(x: 0, y: -100, width: 100, height: 100)
        let screens = [(11, left), (12, right), (13, above)]
        XCTAssertEqual(WindowSelection.display(for: .init(x: -20, y: 5, width: 70, height: 40),
                                               among: screens), 12)
        XCTAssertEqual(WindowSelection.display(for: .init(x: 10, y: -70, width: 30, height: 80),
                                               among: screens), 13)
        XCTAssertNil(WindowSelection.display(for: .init(x: 200, y: 0, width: 50, height: 50),
                                            among: screens))
    }
}
