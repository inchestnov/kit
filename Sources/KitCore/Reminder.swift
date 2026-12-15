import Foundation

public enum ReminderPreset: String, CaseIterable {
    case m5 = "5m", m15 = "15m", m30 = "30m", h1 = "1h", h15 = "1.5h", h2 = "2h"
    case h3 = "3h", h4 = "4h", h6 = "6h"
    case tomorrow9 = "Tomorrow 9", tomorrow12 = "Tomorrow 12", nextWeek = "Next week"

    public func date(from now: Date, calendar: Calendar = .current) -> Date {
        let minutes: Int
        switch self {
        case .m5: minutes = 5
        case .m15: minutes = 15
        case .m30: minutes = 30
        case .h1: minutes = 60
        case .h15: minutes = 90
        case .h2: minutes = 120
        case .h3: minutes = 180
        case .h4: minutes = 240
        case .h6: minutes = 360
        case .tomorrow9, .tomorrow12, .nextWeek:
            let days = self == .nextWeek ? (9 - calendar.component(.weekday, from: now)) % 7 : 1
            let day = calendar.date(byAdding: .day, value: days == 0 ? 7 : days, to: calendar.startOfDay(for: now))!
            return calendar.date(bySettingHour: self == .tomorrow12 ? 12 : 9, minute: 0, second: 0, of: day)!
        }
        return now.addingTimeInterval(Double(minutes) * 60)
    }
}

public struct Reminder: Codable, Identifiable, Equatable {
    public let id: UUID
    public let text: String
    public var due: Date
    public var delivered: Bool
    public init(id: UUID = UUID(), text: String, due: Date, delivered: Bool = false) {
        self.id = id
        self.text = text
        self.due = due
        self.delivered = delivered
    }

    public static func links(in text: String) -> [URL] {
        guard let detector = try? NSDataDetector(types: NSTextCheckingResult.CheckingType.link.rawValue) else { return [] }
        var seen = Set<URL>()
        return detector.matches(in: text, range: NSRange(text.startIndex..., in: text)).compactMap { match in
            guard let url = match.url, let scheme = url.scheme?.lowercased(),
                  ["http", "https"].contains(scheme), url.host != nil,
                  seen.insert(url).inserted else { return nil }
            return url
        }
    }
}
