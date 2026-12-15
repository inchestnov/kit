import AppKit
import SwiftUI
import UserNotifications
import KitCore

@MainActor
final class ReminderService: NSObject, ObservableObject, UNUserNotificationCenterDelegate {
    @Published private(set) var items: [Reminder] = []
    @Published var error: String?
    private var timer: Timer?
    private var checking = false
    private var revision = 0
    private let center = UNUserNotificationCenter.current()
    private let file = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        .appendingPathComponent("Kit/reminders.json")

    func start() {
        guard Bundle.main.bundleURL.pathExtension == "app" else {
            error = "Install Kit.app to enable notifications."
            return
        }
        if FileManager.default.fileExists(atPath: file.path) {
            do { items = try JSONDecoder().decode([Reminder].self, from: Data(contentsOf: file)) }
            catch { self.error = "Unable to load reminders: " + error.localizedDescription; return }
        }
        center.delegate = self
        let open = UNNotificationAction(identifier: "open", title: "Open link", options: [.foreground])
        let snooze = UNNotificationAction(identifier: "snooze", title: "Snooze 15m")
        let done = UNNotificationAction(identifier: "done", title: "Done")
        center.setNotificationCategories([
            UNNotificationCategory(identifier: "reminder", actions: [done, snooze], intentIdentifiers: []),
            UNNotificationCategory(identifier: "linkedReminder", actions: [open, snooze, done], intentIdentifiers: [])
        ])
        timer = Timer.scheduledTimer(withTimeInterval: 300, repeats: true) { [weak self] _ in
            Task { @MainActor in await self?.reconcile() }
        }
        timer?.tolerance = 15
        NSWorkspace.shared.notificationCenter.addObserver(self, selector: #selector(wake),
            name: NSWorkspace.didWakeNotification, object: nil)
        Task { await reconcile() }
    }

    @objc private func wake() { Task { await reconcile() } }

    private func save(_ value: [Reminder]) throws {
        try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try JSONEncoder().encode(value).write(to: file, options: .atomic)
        items = value
        revision += 1
    }

    func add(text: String, due: Date) async -> Bool {
        guard Bundle.main.bundleURL.pathExtension == "app", !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              due > Date() else { error = "Enter text and a future date in the installed app."; return false }
        do {
            guard try await center.requestAuthorization(options: [.alert, .sound]) else {
                error = "Allow Kit notifications in System Settings."; return false
            }
            let item = Reminder(text: text, due: due)
            try save(items + [item])
            do { try await schedule(item) }
            catch { self.error = "Saved, but notification scheduling failed: " + error.localizedDescription; return true }
            self.error = nil
            return true
        } catch { self.error = error.localizedDescription; return false }
    }

    private func schedule(_ item: Reminder) async throws {
        let content = UNMutableNotificationContent()
        content.title = "Kit Reminder"
        content.body = item.text
        content.sound = .default
        content.categoryIdentifier = Reminder.links(in: item.text).isEmpty ? "reminder" : "linkedReminder"
        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: max(1, item.due.timeIntervalSinceNow), repeats: false)
        try await center.add(UNNotificationRequest(identifier: item.id.uuidString, content: content, trigger: trigger))
    }

    func remove(_ id: UUID) {
        do {
            try save(items.filter { $0.id != id })
            center.removePendingNotificationRequests(withIdentifiers: [id.uuidString])
            center.removeDeliveredNotifications(withIdentifiers: [id.uuidString])
        } catch { self.error = error.localizedDescription }
    }

    func snooze(_ id: UUID) async {
        guard let index = items.firstIndex(where: { $0.id == id }) else { return }
        var next = items
        next[index].due = Date().addingTimeInterval(900)
        next[index].delivered = false
        do {
            try save(next)
            center.removeDeliveredNotifications(withIdentifiers: [id.uuidString])
            try await schedule(next[index])
        } catch { self.error = error.localizedDescription }
    }

    private func reconcile() async {
        guard !checking else { return }
        checking = true
        defer { checking = false }
        let snapshot = revision
        let pending = Set(await center.pendingNotificationRequests().map { $0.identifier })
        let delivered = Set(await center.deliveredNotifications().map { $0.request.identifier })
        guard snapshot == revision else { return }
        var next = items
        for i in next.indices where delivered.contains(next[i].id.uuidString) { next[i].delivered = true }
        if next != items {
            do { try save(next) } catch { self.error = error.localizedDescription; return }
        }
        let current = revision
        for item in next where !item.delivered && !pending.contains(item.id.uuidString) {
            guard current == revision else { return }
            do { try await schedule(item) } catch { self.error = error.localizedDescription }
        }
    }

    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter,
        willPresent notification: UNNotification) async -> UNNotificationPresentationOptions {
        [.banner, .list, .sound]
    }

    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse) async {
        let action = response.actionIdentifier
        let identifier = response.notification.request.identifier
        await handle(action: action, identifier: identifier)
    }

    private func handle(action: String, identifier: String) async {
        guard let id = UUID(uuidString: identifier), let item = items.first(where: { $0.id == id }) else { return }
        if action == "done" { remove(id); return }
        if action == "snooze" { await snooze(id); return }
        var next = items
        if let i = next.firstIndex(where: { $0.id == id }) { next[i].delivered = true }
        do { try save(next) } catch { self.error = error.localizedDescription }
        if action == "open" || action == UNNotificationDefaultActionIdentifier {
            openLinks(item)
        }
    }

    func openLinks(_ item: Reminder) {
        let links = Reminder.links(in: item.text)
        if links.count == 1 { NSWorkspace.shared.open(links[0]); return }
        guard !links.isEmpty else { return }
        let alert = NSAlert()
        alert.messageText = "Open link"
        for link in links { alert.addButton(withTitle: link.absoluteString) }
        alert.addButton(withTitle: "Cancel")
        NSApp.activate(ignoringOtherApps: true)
        let index = alert.runModal().rawValue - NSApplication.ModalResponse.alertFirstButtonReturn.rawValue
        if links.indices.contains(index) { NSWorkspace.shared.open(links[index]) }
    }
}
