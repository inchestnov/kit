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
    private let model = PickerModel()
    private let loginService = SMAppService.mainApp
    private let logger = Logger(subsystem: "com.inchestnov.kit", category: "app")
    private var statusItem: NSStatusItem!
    private var loginItem: NSMenuItem!
    private var shortcut: GlobalShortcut?
    private var shortcutError: OSStatus?
    private var windowShortcuts: [GlobalShortcut] = []
    private lazy var windowSwitcher = WindowSwitcher(
        activateKit: { [weak self] in self?.activateKit() },
        activate: { [weak self] in self?.activate($0) }
    )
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
        configureWindowShortcuts()
        configureMenu()
        let shortcut = GlobalShortcut { [weak self] in self?.togglePicker() }
        let result = shortcut.register()
        self.shortcut = shortcut
        if result != noErr {
            shortcutError = result
            logger.warning("Could not register Option+Space (\(result)).")
        }
        clipboard.start()
        configureFirstLaunch()
    }

    private func configureMenu() {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        if let button = item.button {
            button.image = NSImage(systemSymbolName: "clipboard", accessibilityDescription: "Kit")
            button.image?.isTemplate = true
            button.toolTip = "Kit · Clipboard History & Window Switcher"
        }
        let menu = NSMenu()
        menu.delegate = self
        let historyItem = NSMenuItem(title: "Clipboard History", action: #selector(openFromMenu), keyEquivalent: "")
        historyItem.target = self
        menu.addItem(historyItem)
        let hint = windowShortcuts.isEmpty ? "" : " (⌥ Tab)"
        let windows = NSMenuItem(title: "Window Switcher" + hint, action: #selector(openWindowsFromMenu), keyEquivalent: "")
        windows.target = self
        menu.addItem(windows)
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

    private func configureWindowShortcuts() {
        let forward = GlobalShortcut(keyCode: UInt32(kVK_Tab), identifier: 2) { [weak self] in
            self?.openWindows(step: 1)
        }
        let status = forward.register()
        guard status == noErr else {
            logger.warning("Could not register Option+Tab (\(status)); use Window Switcher in the menu.")
            return
        }
        windowShortcuts.append(forward)
        let reverse = GlobalShortcut(keyCode: UInt32(kVK_Tab), modifiers: UInt32(optionKey | shiftKey),
                                     identifier: 3) { [weak self] in self?.openWindows(step: -1) }
        if reverse.register() == noErr { windowShortcuts.append(reverse) }
    }

    @objc private func openWindowsFromMenu() {
        DispatchQueue.main.async { [weak self] in self?.openWindows(step: 1) }
    }

    private func openWindows(step: Int) {
        guard pasteToken == nil else { return }
        rememberForeground()
        if panel?.isVisible == true { dismiss(restore: false) }
        windowSwitcher.show(from: lastExternalApp, step: step)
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
        windowSwitcher.dismiss(restore: false)
        windowSwitcher.cancelFocus()
        rememberForeground()
        sourceApp = lastExternalApp
        clipboard.poll()
        model.entries = clipboard.history.entries
        model.selected = 0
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
        let view = HistoryView(model: model) { [weak self] i in
            self?.model.selected = i
            self?.pasteSelected()
        }
        let hosting = NSHostingView(rootView: view.clipShape(RoundedRectangle(cornerRadius: 16)))
        hosting.sizingOptions = []
        picker.contentView = hosting
        picker.setFrame(rect, display: false)
        picker.onMove = { [weak self] in self?.model.move($0) }
        picker.onPaste = { [weak self] in self?.pasteSelected() }
        picker.onDismiss = { [weak self] in self?.dismiss(restore: true) }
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

    private func pasteSelected() {
        guard model.entries.indices.contains(model.selected) else { NSSound.beep(); return }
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
        let text = model.entries[model.selected].text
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
