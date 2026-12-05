import AppKit
import ApplicationServices
import KitCore

struct SwitcherDisplay {
    let id: CGDirectDisplayID
    let name: String
    let bounds: CGRect

    static func snapshot() -> [Self] {
        NSScreen.screens.compactMap { screen -> Self? in
            guard let number = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber
            else { return nil }
            let id = number.uint32Value
            return Self(id: id, name: screen.localizedName, bounds: CGDisplayBounds(id))
        }.sorted {
            if $0.bounds.minX != $1.bounds.minX { return $0.bounds.minX < $1.bounds.minX }
            if $0.bounds.minY != $1.bounds.minY { return $0.bounds.minY < $1.bounds.minY }
            return $0.id < $1.id
        }
    }
}

enum WindowCatalog {
    struct Application {
        let pid: pid_t
        let name: String
    }

    struct Entry {
        let choice: WindowChoice
        let pid: pid_t
        let icon: String
        let minimized: Bool
        let element: AXUIElement
    }

    struct Snapshot {
        let entries: [Entry]
        let currentWindow: Int?
    }

    static func collect(apps: [Application], displays: [SwitcherDisplay], foreground: pid_t?) -> Snapshot {
        let frames = displays.map { ($0.id, $0.bounds) }
        var entries: [Entry] = []
        var current: Int?
        for app in apps {
            let element = AXUIElementCreateApplication(app.pid)
            AXUIElementSetMessagingTimeout(element, 0.18)
            let windows = value(element, kAXWindowsAttribute) as? [AXUIElement] ?? []
            let focused = app.pid == foreground ? value(element, kAXFocusedWindowAttribute) : nil
            for window in windows {
                AXUIElementSetMessagingTimeout(window, 0.12)
                // Pick real app windows (including dialogs), not popovers, menus or sheets.
                guard value(window, kAXRoleAttribute) as? String == kAXWindowRole else { continue }
                let subrole = value(window, kAXSubroleAttribute) as? String
                guard subrole != kAXSystemFloatingWindowSubrole else { continue }
                let id = entries.count
                if let focused, CFEqual(focused, window) { current = id }
                let title = (value(window, kAXTitleAttribute) as? String ?? "")
                    .trimmingCharacters(in: .whitespacesAndNewlines)
                let minimized = value(window, kAXMinimizedAttribute) as? Bool ?? false
                let bounds = bounds(of: window)
                let display = bounds.flatMap { WindowSelection.display(for: $0, among: frames) }
                let choice = WindowChoice(id: id, title: title.isEmpty ? "Untitled Window" : title,
                                          application: app.name, display: display)
                let icon = subrole == kAXDialogSubrole ? "macwindow.badge.plus" : "macwindow"
                entries.append(Entry(choice: choice, pid: app.pid, icon: icon, minimized: minimized, element: window))
            }
        }
        let grouped = displays.flatMap { display in entries.filter { $0.choice.display == display.id } }
        return Snapshot(entries: grouped + entries.filter { $0.choice.display == nil }, currentWindow: current)
    }

    static func front(_ entry: Entry) -> Bool {
        let window = entry.element
        // Confirm that the AX object still refers to a live window before acting.
        guard value(window, kAXRoleAttribute) as? String == kAXWindowRole else { return false }
        if value(window, kAXMinimizedAttribute) as? Bool == true,
           AXUIElementSetAttributeValue(window, kAXMinimizedAttribute as CFString, kCFBooleanFalse) != .success {
            return false
        }
        let result = AXUIElementPerformAction(window, kAXRaiseAction as CFString)
        if result == .success {
            _ = AXUIElementSetAttributeValue(window, kAXMainAttribute as CFString, kCFBooleanTrue)
        }
        return result == .success
    }

    private static func value(_ element: AXUIElement, _ name: String) -> CFTypeRef? {
        var raw: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, name as CFString, &raw) == .success else { return nil }
        return raw
    }

    private static func bounds(of window: AXUIElement) -> CGRect? {
        guard let position = value(window, kAXPositionAttribute),
              let size = value(window, kAXSizeAttribute),
              CFGetTypeID(position) == AXValueGetTypeID(),
              CFGetTypeID(size) == AXValueGetTypeID() else { return nil }
        var origin = CGPoint.zero
        var dimensions = CGSize.zero
        guard AXValueGetValue(position as! AXValue, .cgPoint, &origin),
              AXValueGetValue(size as! AXValue, .cgSize, &dimensions),
              dimensions.width > 0, dimensions.height > 0 else { return nil }
        return CGRect(origin: origin, size: dimensions)
    }
}
