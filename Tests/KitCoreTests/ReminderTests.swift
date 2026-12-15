import XCTest
@testable import KitCore

final class ReminderTests: XCTestCase {
    func testIntervals() {
        let now = Date(timeIntervalSince1970: 0)
        let presets: [ReminderPreset] = [.m5,.m15,.m30,.h1,.h15,.h2,.h3,.h4,.h6]
        for (preset, minutes) in zip(presets, [5,15,30,60,90,120,180,240,360]) {
            XCTAssertEqual(preset.date(from: now).timeIntervalSince(now), Double(minutes * 60))
        }
    }
    func testCalendarPresets() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        let monday = calendar.date(from: DateComponents(year: 2026, month: 12, day: 14, hour: 10))!
        XCTAssertEqual(ReminderPreset.nextWeek.date(from: monday, calendar: calendar),
                       calendar.date(from: DateComponents(year: 2026, month: 12, day: 21, hour: 9))!)
        XCTAssertEqual(ReminderPreset.tomorrow12.date(from: monday, calendar: calendar),
                       calendar.date(from: DateComponents(year: 2026, month: 12, day: 15, hour: 12))!)
    }
    func testLinksAndPersistence() throws {
        let item = Reminder(text: "Read https://example.com/a and https://example.com/a", due: Date())
        XCTAssertEqual(Reminder.links(in: item.text).map(\.absoluteString), ["https://example.com/a"])
        XCTAssertEqual(try JSONDecoder().decode(Reminder.self, from: JSONEncoder().encode(item)), item)
    }
}
