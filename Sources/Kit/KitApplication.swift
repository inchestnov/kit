import AppKit
import ApplicationServices
import Carbon
import KitCore
import OSLog
import ServiceManagement
import SwiftUI

@main
struct KitApplication {
    @MainActor static func main() {
        if CommandLine.arguments.dropFirst().first == "--version" {
            print("Kit \(Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") ?? "dev")")
            return
        }
        let app = NSApplication.shared
        let delegate = AppDelegate()
        app.setActivationPolicy(.accessory)
        app.delegate = delegate
        withExtendedLifetime(delegate) { app.run() }
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private let clipboard = ClipboardMonitor()
    private let reminders = ReminderService()
    private var reminderShortcut: GlobalShortcut?
    private var reminderWindow: NSWindow?
    private let model = PickerModel()
    private let loginService = SMAppService.mainApp
    private let logger = Logger(subsystem: "com.inchestnov.kit", category: "app")
    private var statusItem: NSStatusItem!
    private var loginItem: NSMenuItem!
    private var shortcut: GlobalShortcut?
    private var shortcutError: OSStatus?
    private var panel: HistoryPanel?
    private var sourceApp: NSRunningApplication?
    private var lastExternalApp: NSRunningApplication?
    private var pasteToken: UUID?
    private var didPromptForAccessibility = false

    func applicationDidFinishLaunching(_ notification: Notification) {
        rememberForeground()
        NSWorkspace.shared.notificationCenter.addObserver(
            self, selector: #selector(workspaceDidActivate(_:)),
            name: NSWorkspace.didActivateApplicationNotification, object: nil
        )
        configureMenu()
        let shortcut = GlobalShortcut { [weak self] in self?.togglePicker() }
        let result = shortcut.register()
        self.shortcut = shortcut
        if result != noErr {
            shortcutError = result
            logger.warning("Could not register Option+Space (\(result)).")
        }
        let reminderShortcut = GlobalShortcut(modifiers: UInt32(optionKey | cmdKey), identifier: 2) { [weak self] in self?.openReminder() }
        if reminderShortcut.register() != noErr { logger.warning("Could not register Option+Command+Space.") }
        self.reminderShortcut = reminderShortcut
        reminders.start()
        clipboard.start()
        configureFirstLaunch()
    }

    private func configureMenu() {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        if let button = item.button {
            button.image = NSImage(systemSymbolName: "clipboard", accessibilityDescription: "Kit")
            button.image?.isTemplate = true
            button.toolTip = "Kit · Clipboard History"
        }
        let menu = NSMenu()
        menu.delegate = self
        let historyItem = NSMenuItem(title: "Clipboard History", action: #selector(openFromMenu), keyEquivalent: "")
        historyItem.target = self
        menu.addItem(historyItem)
        let reminderItem = NSMenuItem(title: "New Reminder…", action: #selector(openReminder), keyEquivalent: "")
        reminderItem.target = self
        menu.addItem(reminderItem)
        let listItem = NSMenuItem(title: "Reminders…", action: #selector(openReminderList), keyEquivalent: "")
        listItem.target = self
        menu.addItem(listItem)
        loginItem = NSMenuItem(title: "Launch at Login", action: #selector(toggleLogin), keyEquivalent: "")
        loginItem.target = self
        menu.addItem(loginItem)
        menu.addItem(.separator())
        let quit = NSMenuItem(title: "Quit Kit", action: #selector(quitKit), keyEquivalent: "")
        quit.target = self
        menu.addItem(quit)
        statusItem = item
        item.menu = menu
    }

    func menuWillOpen(_ menu: NSMenu) {
        rememberForeground()
        syncLoginMenu()
    }

    @objc private func quitKit() { NSApplication.shared.terminate(nil) }

    @objc private func workspaceDidActivate(_ notification: Notification) {
        rememberForeground()
    }

    private func rememberForeground() {
        if let app = NSWorkspace.shared.frontmostApplication,
           app.processIdentifier != ProcessInfo.processInfo.processIdentifier {
            lastExternalApp = app
        }
    }

    private func configureFirstLaunch() {
        guard Bundle.main.bundleURL.pathExtension == "app" else { return }
        let defaults = UserDefaults.standard
        guard !defaults.bool(forKey: "didRequestDefaultLaunchAtLogin") else { return }
        defaults.set(true, forKey: "didRequestDefaultLaunchAtLogin")
        guard loginService.status == .notRegistered else { return }
        do { try loginService.register() }
        catch { logger.warning("Launch at Login could not be registered automatically.") }
    }

    private func syncLoginMenu() {
        switch loginService.status {
        case .enabled: loginItem.state = .on
        case .requiresApproval: loginItem.state = .mixed
        default: loginItem.state = .off
        }
    }

    @objc private func toggleLogin() {
        do {
            switch loginService.status {
            case .enabled: try loginService.unregister()
            case .requiresApproval: SMAppService.openSystemSettingsLoginItems()
            default:
                try loginService.register()
                if loginService.status == .requiresApproval { SMAppService.openSystemSettingsLoginItems() }
            }
        } catch {
            showAlert("Couldn’t change Launch at Login", details: error.localizedDescription)
        }
        syncLoginMenu()
    }

    @objc private func openFromMenu() {
        // Let AppKit end menu tracking before making the picker key.
        DispatchQueue.main.async { [weak self] in self?.togglePicker() }
    }

    @objc private func openReminder() {
        showReminderWindow(list: false)
    }

    @objc private func openReminderList() {
        showReminderWindow(list: true)
    }

    private func showReminderWindow(list: Bool) {
        if panel != nil { dismiss(restore: false) }
        reminderWindow?.close()
        let window = ReminderWindow(contentRect: NSRect(x: 0, y: 0, width: 440, height: 480),
                                    styleMask: [.titled, .closable, .fullSizeContentView],
                                    backing: .buffered, defer: false)
        window.title = list ? "Reminders" : "New Reminder"
        window.isReleasedWhenClosed = false
        window.level = .floating
        window.collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary]
        window.contentView = NSHostingView(rootView: ReminderView(service: reminders, list: list, close: { [weak window] in window?.close() }))
        if let screen = NSScreen.screens.first(where: { $0.frame.contains(NSEvent.mouseLocation) }) ?? NSScreen.main {
            let frame = screen.visibleFrame
            window.setFrameOrigin(NSPoint(x: frame.midX - window.frame.width / 2, y: frame.midY - window.frame.height / 2))
        }
        reminderWindow = window
        activateKit()
        window.makeKeyAndOrderFront(nil)
    }

    private func activateKit() {
        if #available(macOS 14, *) { NSApp.activate() }
        else { NSApp.activate(ignoringOtherApps: true) }
    }

    private func activate(_ app: NSRunningApplication) {
        guard !app.isTerminated else { return }
        if #available(macOS 14, *) {
            NSApp.yieldActivation(to: app)
            _ = app.activate(options: [])
        } else {
            _ = app.activate(options: .activateIgnoringOtherApps)
        }
    }

    private func togglePicker() {
        if panel?.isVisible == true {
            dismiss(restore: true)
            return
        }
        guard pasteToken == nil else { return }
        rememberForeground()
        sourceApp = lastExternalApp
        clipboard.poll()
        model.entries = clipboard.history.entries
        model.query = ""
        model.selected = 0
        model.cancelAction()
        model.focusSearch = true
        model.warning = clipboard.warning ?? (shortcutError == nil ? nil : "Option–Space is unavailable. Use the menu bar, or free the shortcut in macOS settings.")
        let cursor = NSEvent.mouseLocation
        let screen = NSScreen.screens.first(where: { $0.frame.contains(cursor) }) ?? NSScreen.main
        guard let bounds = screen?.visibleFrame else { return }
        let size = NSSize(width: min(620, bounds.width - 24), height: min(510, bounds.height - 24))
        let rect = NSRect(x: bounds.midX - size.width / 2, y: bounds.midY - size.height / 2,
                          width: size.width, height: size.height).integral
        let picker = HistoryPanel(contentRect: rect, styleMask: [.borderless, .fullSizeContentView],
                                  backing: .buffered, defer: false)
        picker.title = "Clipboard History"
        picker.isReleasedWhenClosed = false
        picker.isFloatingPanel = true
        picker.level = .floating
        picker.collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary]
        picker.backgroundColor = .clear
        picker.isOpaque = false
        picker.hasShadow = true
        let view = HistoryView(model: model, choose: { [weak self] i in
            self?.model.selected = i
            self?.pasteSelected()
        }, performAction: { [weak self] in self?.performAction($0) })
        let hosting = NSHostingView(rootView: view.clipShape(RoundedRectangle(cornerRadius: 16)))
        hosting.sizingOptions = []
        picker.contentView = hosting
        picker.setFrame(rect, display: false)
        picker.onKey = { [weak self] key, editingSearch in
            self?.handleKey(key, editingSearch: editingSearch) ?? false
        }
        picker.shouldFocusSearch = { [weak self] in self?.model.mode == .list }
        picker.onActions = { [weak self, weak picker] in
            guard let self, self.model.mode == .list, self.model.selectedEntry != nil else { return }
            self.model.openActions()
            picker?.makeFirstResponder(picker)
        }
        picker.onLostFocus = { [weak self, weak picker] in
            DispatchQueue.main.async {
                guard let self, let picker, self.panel === picker, !picker.isKeyWindow else { return }
                self.dismiss(restore: false)
            }
        }
        panel = picker
        activateKit()
        picker.makeKeyAndOrderFront(nil)
    }

    private func dismiss(restore: Bool) {
        let target = sourceApp
        let oldPanel = panel
        panel = nil
        sourceApp = nil
        oldPanel?.orderOut(nil)
        if restore, let target { activate(target) }
    }

    private func handleKey(_ key: Int, editingSearch: Bool) -> Bool {
        switch key {
        case kVK_Escape:
            if model.mode == .list { dismiss(restore: true) }
            else { model.cancelAction(); panel?.focusSearch() }
        case kVK_LeftArrow:
            guard !editingSearch, model.mode != .list else { return false }
            model.cancelAction()
            panel?.focusSearch()
        case kVK_RightArrow:
            guard !editingSearch, model.mode == .list else { return false }
            model.openActions()
            panel?.makeFirstResponder(panel)
        case kVK_DownArrow, kVK_UpArrow:
            if case .preview = model.mode { return false }
            model.move(key == kVK_DownArrow ? 1 : -1)
        case kVK_Return, kVK_ANSI_KeypadEnter:
            if model.mode == .actions { performAction(model.action) }
            else { pasteSelected() }
        default: return false
        }
        return true
    }

    private func performAction(_ action: Int) {
        guard model.mode == .actions, let entry = model.selectedEntry else { return }
        if action == 0 {
            clipboard.togglePin(id: entry.id)
            model.refresh(clipboard.history.entries, keeping: entry.id)
            model.warning = clipboard.warning
        } else {
            model.previewJSON()
        }
        if model.mode == .list { panel?.focusSearch() }
        else { panel?.makeFirstResponder(panel) }
    }

    private func pasteSelected() {
        guard let entry = model.selectedEntry else { NSSound.beep(); return }
        guard let target = sourceApp, !target.isTerminated else {
            model.warning = "No previous app is available to receive the paste."
            NSSound.beep()
            return
        }
        guard AXIsProcessTrusted() else {
            model.warning = "Allow Kit in System Settings → Privacy & Security → Accessibility, then try again."
            if !didPromptForAccessibility {
                didPromptForAccessibility = true
                let prompt = kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String
                _ = AXIsProcessTrustedWithOptions([prompt: true] as CFDictionary)
            }
            return
        }
        let text: String
        if case let .preview(formatted) = model.mode { text = formatted }
        else { text = entry.text }
        let token = UUID()
        pasteToken = token
        dismiss(restore: false)
        activate(target)
        waitForFocus(target: target, text: text, token: token, attempts: 20)
    }

    private func waitForFocus(target: NSRunningApplication, text: String, token: UUID, attempts: Int) {
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.06) { [weak self] in
            guard let self, self.pasteToken == token else { return }
            if self.targetHasFocus(target) {
                // App focus can settle slightly before its text responder does.
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.08) { [weak self] in
                    guard let self, self.pasteToken == token else { return }
                    defer { self.pasteToken = nil }
                    guard self.targetHasFocus(target), AXIsProcessTrusted(),
                          let down = CGEvent(keyboardEventSource: nil, virtualKey: CGKeyCode(kVK_ANSI_V), keyDown: true),
                          let up = CGEvent(keyboardEventSource: nil, virtualKey: CGKeyCode(kVK_ANSI_V), keyDown: false),
                          self.clipboard.preparePaste(text) else { NSSound.beep(); return }
                    down.flags = .maskCommand
                    up.flags = .maskCommand
                    down.post(tap: .cghidEventTap)
                    up.post(tap: .cghidEventTap)
                }
            } else if attempts > 1, !target.isTerminated,
                      NSWorkspace.shared.frontmostApplication?.processIdentifier == ProcessInfo.processInfo.processIdentifier {
                self.waitForFocus(target: target, text: text, token: token, attempts: attempts - 1)
            } else if attempts > 1, !target.isTerminated,
                      NSWorkspace.shared.frontmostApplication == nil {
                self.waitForFocus(target: target, text: text, token: token, attempts: attempts - 1)
            } else {
                // A different app is active. Never send text there.
                self.pasteToken = nil
                NSSound.beep()
            }
        }
    }

    private func targetHasFocus(_ target: NSRunningApplication) -> Bool {
        !target.isTerminated && NSWorkspace.shared.frontmostApplication?.processIdentifier == target.processIdentifier
    }

    private func showAlert(_ title: String, details: String) {
        let alert = NSAlert()
        alert.messageText = title
        alert.informativeText = details
        alert.addButton(withTitle: "OK")
        activateKit()
        alert.runModal()
    }
}
