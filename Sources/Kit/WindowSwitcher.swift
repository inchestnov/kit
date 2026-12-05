import AppKit
import ApplicationServices
import SwiftUI

@MainActor
final class WindowSwitcher {
    private var panel: WindowSwitcherPanel?
    private var model: WindowSwitcherModel?
    private var source: NSRunningApplication?
    private var focusToken: UUID?
    private let catalogQueue = DispatchQueue(label: "com.inchestnov.kit.windows", qos: .userInitiated)
    private let activateKit: () -> Void
    private let activate: (NSRunningApplication) -> Void

    init(activateKit: @escaping () -> Void, activate: @escaping (NSRunningApplication) -> Void) {
        self.activateKit = activateKit
        self.activate = activate
    }

    func show(from source: NSRunningApplication?, step: Int = 1) {
        if let model, panel?.isVisible == true {
            model.move(step)
            return
        }
        // Opening a new picker cancels any in-flight focus retry.
        focusToken = nil
        let pointer = NSEvent.mouseLocation
        let screen = NSScreen.screens.first { $0.frame.contains(pointer) } ?? NSScreen.main
        guard let screen else { return }
        let bounds = screen.visibleFrame
        let width = min(570, bounds.width - 24)
        let height = min(470, bounds.height - 24)
        let rect = NSRect(x: bounds.midX - width / 2, y: bounds.midY - height / 2,
                          width: width, height: height).integral
        let displays = SwitcherDisplay.snapshot()
        let display = (screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.uint32Value
        let needsPermission = !AXIsProcessTrusted()
        let model = WindowSwitcherModel(displays: displays, preferredDisplay: display,
                                        needsPermission: needsPermission)
        let panel = WindowSwitcherPanel(contentRect: rect, styleMask: [.borderless, .fullSizeContentView],
                                        backing: .buffered, defer: false)
        panel.title = "Window Switcher"
        panel.isReleasedWhenClosed = false
        panel.isFloatingPanel = true
        panel.level = .floating
        panel.collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary]
        panel.backgroundColor = .clear
        panel.isOpaque = false
        panel.hasShadow = true
        let view = WindowSwitcherView(model: model, choose: { [weak self] in self?.choose($0) },
                                      grant: { [weak self] in self?.requestAccess() })
        let hosting = NSHostingView(rootView: view.clipShape(RoundedRectangle(cornerRadius: 16)))
        hosting.sizingOptions = []
        panel.contentView = hosting
        panel.setFrame(rect, display: false)
        panel.onMove = { [weak model] in model?.move($0) }
        panel.onDisplay = { [weak model] in model?.moveDisplay($0) ?? false }
        panel.onChoose = { [weak self, weak model] in self?.choose(model?.selection.selectedID) }
        panel.onDismiss = { [weak self] in self?.dismiss(restore: true) }
        panel.onLostFocus = { [weak self, weak panel] in
            DispatchQueue.main.async {
                guard let self, let panel, self.panel === panel, !panel.isKeyWindow else { return }
                self.dismiss(restore: false)
            }
        }
        self.model = model
        self.panel = panel
        self.source = source
        if !needsPermission {
            let ownPID = ProcessInfo.processInfo.processIdentifier
            let foreground = source?.processIdentifier
            let apps = NSWorkspace.shared.runningApplications
                .filter { $0.activationPolicy == .regular && $0.processIdentifier != ownPID && !$0.isTerminated }
                .map { WindowCatalog.Application(pid: $0.processIdentifier, name: $0.localizedName ?? "Application") }
            catalogQueue.async { [weak self, weak model] in
                let snapshot = WindowCatalog.collect(apps: apps, displays: displays, foreground: foreground)
                DispatchQueue.main.async {
                    guard let self, let model, self.model === model else { return }
                    model.apply(snapshot, reverse: step < 0)
                }
            }
        }
        activateKit()
        panel.makeKeyAndOrderFront(nil)
    }

    func dismiss(restore: Bool) {
        guard let panel else { return }
        let target = source
        self.panel = nil
        model = nil
        source = nil
        panel.orderOut(nil)
        if restore, let target { activate(target) }
    }

    func cancelFocus() { focusToken = nil }

    private func choose(_ id: Int?) {
        guard let entry = model?.entry(id),
              let target = NSRunningApplication(processIdentifier: entry.pid),
              !target.isTerminated else { NSSound.beep(); return }
        let previous = source?.processIdentifier
        let token = UUID()
        focusToken = token
        dismiss(restore: false)
        if target.isHidden { _ = target.unhide() }
        activate(target)
        front(entry, previous: previous, token: token, retries: 12)
    }

    private func front(_ choice: WindowCatalog.Entry, previous: pid_t?, token: UUID, retries: Int) {
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.045) { [weak self] in
            guard let self, self.focusToken == token else { return }
            let active = NSWorkspace.shared.frontmostApplication?.processIdentifier
            if active == choice.pid {
                self.focusToken = nil
                if !WindowCatalog.front(choice) { NSSound.beep() }
            } else if retries > 0 && (active == nil || active == previous
                                     || active == ProcessInfo.processInfo.processIdentifier) {
                self.front(choice, previous: previous, token: token, retries: retries - 1)
            } else {
                self.focusToken = nil
                NSSound.beep()
            }
        }
    }

    private func requestAccess() {
        let prompt = kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String
        if AXIsProcessTrustedWithOptions([prompt: true] as CFDictionary) {
            let target = source
            dismiss(restore: false)
            show(from: target)
        }
    }
}
