import Foundation
#if canImport(CoreGraphics)
import CoreGraphics
#endif

public struct WindowChoice: Identifiable, Equatable {
    public let id: Int
    public let title: String
    public let application: String
    public let display: UInt32?

    public init(id: Int, title: String, application: String, display: UInt32?) {
        self.id = id
        self.title = title
        self.application = application
        self.display = display
    }
}

public struct WindowSelection {
    public let windows: [WindowChoice]
    // The supplied order describes the physical left-to-right arrangement.
    public let displays: [UInt32]
    public private(set) var matches: [WindowChoice] = []
    public private(set) var selectedID: Int?

    public init(windows: [WindowChoice], displays: [UInt32], preferredDisplay: UInt32? = nil,
                currentWindow: Int? = nil, reverse: Bool = false) {
        self.windows = windows
        self.displays = displays
        self.matches = windows
        let alternatives = windows.filter { $0.id != currentWindow }
        let nearby = preferredDisplay.map { display in alternatives.filter { $0.display == display } } ?? []
        selectedID = reverse
            ? nearby.last?.id ?? alternatives.last?.id ?? windows.last?.id
            : nearby.first?.id ?? alternatives.first?.id ?? windows.first?.id
    }

    public mutating func filter(_ query: String) {
        let terms = query.split(whereSeparator: { $0.isWhitespace }).map(String.init)
        matches = terms.isEmpty ? windows : windows.filter { window in
            terms.allSatisfy { term in
                let options: String.CompareOptions = [.caseInsensitive, .diacriticInsensitive, .widthInsensitive]
                return window.title.range(of: term, options: options) != nil
                    || window.application.range(of: term, options: options) != nil
            }
        }
        if !matches.contains(where: { $0.id == selectedID }) { selectedID = matches.first?.id }
    }

    public mutating func move(_ step: Int) {
        guard !matches.isEmpty else { return }
        guard let i = matches.firstIndex(where: { $0.id == selectedID }) else {
            selectedID = (step < 0 ? matches.last : matches.first)?.id
            return
        }
        selectedID = matches[(i + (step < 0 ? -1 : 1) + matches.count) % matches.count].id
    }

    public mutating func moveDisplay(_ step: Int) {
        let available = displays.filter { display in matches.contains { $0.display == display } }
        guard !available.isEmpty else { return }
        let current = matches.first { $0.id == selectedID }?.display
        let destination: UInt32
        if let index = available.firstIndex(where: { $0 == current }) {
            let next = index + (step < 0 ? -1 : 1)
            guard available.indices.contains(next) else { return }
            destination = available[next]
        } else {
            destination = step < 0 ? available[available.count - 1] : available[0]
        }
        selectedID = matches.first { $0.display == destination }?.id
    }

    public static func display<T>(for bounds: CGRect, among displays: [(T, CGRect)]) -> T? {
        var largest: CGFloat = 0
        var result: T?
        for (id, frame) in displays {
            let overlap = bounds.intersection(frame)
            guard !overlap.isNull else { continue }
            let area = overlap.width * overlap.height
            if area > largest {
                largest = area
                result = id
            }
        }
        return result
    }
}
