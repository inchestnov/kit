import AppKit
import KitCore
import OSLog

final class ClipboardMonitor {
    private let pasteboard = NSPasteboard.general
    private let store: ClipboardStore
    private let logger = Logger(subsystem: "com.inchestnov.kit", category: "clipboard")
    private var lastChange: Int
    private var timer: Timer?
    private var canWrite = true
    private(set) var warning: String?
    private(set) var history = ClipboardHistory()

    init() {
        let folder = URL.applicationSupportDirectory.appendingPathComponent("Kit", isDirectory: true)
        store = ClipboardStore(url: folder.appendingPathComponent("history.json"))
        // Don't retrospectively record a clipboard item that predates launch.
        lastChange = pasteboard.changeCount
        do {
            history = try store.load()
        } catch {
            canWrite = false
            warning = "Saved history could not be read. New entries are kept for this session only."
            logger.error("History could not be loaded; original file left untouched.")
        }
    }

    func start() {
        let timer = Timer(timeInterval: 0.75, repeats: true) { [weak self] _ in
            self?.poll()
        }
        timer.tolerance = 0.15
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    deinit { timer?.invalidate() }

    func poll() {
        let snapshot = pasteboard.changeCount
        guard snapshot != lastChange else { return }
        guard let items = pasteboard.pasteboardItems else {
            if pasteboard.changeCount == snapshot { lastChange = snapshot }
            return
        }
        let types = items.flatMap { $0.types.map(\.rawValue) }
        guard ClipboardPrivacy.accepts(types: types) else {
            if pasteboard.changeCount == snapshot { lastChange = snapshot }
            return
        }
        let texts = items.compactMap { $0.string(forType: .string) }
        guard pasteboard.changeCount == snapshot else { return }
        lastChange = snapshot
        // Don't retain part of a mixed selection if any text resembles a secret.
        let nonempty = texts.filter { !$0.isEmpty }
        guard !nonempty.isEmpty, nonempty.allSatisfy(ClipboardPrivacy.accepts(text:)) else { return }
        let text = nonempty.joined(separator: "\n")
        guard history.record(text) else { return }
        save()
    }

    func togglePin(id: UUID) {
        guard history.togglePin(id: id) else { return }
        save()
    }

    private func save() {
        guard canWrite else { return }
        do {
            try store.save(history)
            warning = nil
        } catch {
            warning = "History changes are in memory. Kit could not save them to disk."
            logger.error("History could not be saved.")
        }
    }

    @discardableResult
    func preparePaste(_ text: String) -> Bool {
        // Keep the content and the marker on the same item, and ignore our own write.
        let item = NSPasteboardItem()
        guard item.setString(text, forType: .string),
              item.setData(Data(), forType: .init("org.nspasteboard.TransientType")) else { return false }
        let count = pasteboard.clearContents()
        let success = pasteboard.writeObjects([item])
        // clearContents establishes our ownership generation; never skip a
        // subsequent clipboard change from another process.
        lastChange = count
        return success
    }
}
