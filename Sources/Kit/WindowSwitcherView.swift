import AppKit
import Carbon
import KitCore
import SwiftUI

final class WindowSwitcherPanel: NSPanel {
    var onMove: ((Int) -> Void)?
    var onDisplay: ((Int) -> Bool)?
    var onChoose: (() -> Void)?
    var onDismiss: (() -> Void)?
    var onLostFocus: (() -> Void)?

    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { true }

    override func sendEvent(_ event: NSEvent) {
        if event.type == .keyDown {
            let mods = event.modifierFlags.intersection([.command, .option, .control, .shift])
            // Let the input method handle its own candidate navigation and confirmation.
            if mods.isEmpty, (firstResponder as? NSTextView)?.hasMarkedText() != true {
                switch Int(event.keyCode) {
                case kVK_UpArrow: onMove?(-1); return
                case kVK_DownArrow: onMove?(1); return
                case kVK_LeftArrow: if onDisplay?(-1) == true { return }
                case kVK_RightArrow: if onDisplay?(1) == true { return }
                case kVK_Return, kVK_ANSI_KeypadEnter:
                    if !event.isARepeat { onChoose?() }
                    return
                case kVK_Escape: onDismiss?(); return
                default: break
                }
            }
        }
        super.sendEvent(event)
    }

    override func resignKey() {
        super.resignKey()
        onLostFocus?()
    }
}

@MainActor
final class WindowSwitcherModel: ObservableObject {
    @Published var query = "" {
        didSet { selection.filter(query) }
    }
    @Published private(set) var selection = WindowSelection(windows: [], displays: [])
    @Published private(set) var loading: Bool
    let needsPermission: Bool
    let displays: [SwitcherDisplay]
    private var entries: [Int: WindowCatalog.Entry] = [:]
    private let preferredDisplay: UInt32?

    init(displays: [SwitcherDisplay], preferredDisplay: UInt32?, needsPermission: Bool) {
        self.displays = displays
        self.preferredDisplay = preferredDisplay
        self.needsPermission = needsPermission
        self.loading = !needsPermission
    }

    func apply(_ snapshot: WindowCatalog.Snapshot, reverse: Bool) {
        entries = Dictionary(uniqueKeysWithValues: snapshot.entries.map { ($0.choice.id, $0) })
        selection = WindowSelection(windows: snapshot.entries.map(\.choice), displays: displays.map(\.id),
                                    preferredDisplay: preferredDisplay, currentWindow: snapshot.currentWindow, reverse: reverse)
        selection.filter(query)
        loading = false
    }

    func move(_ step: Int) { selection.move(step) }

    func moveDisplay(_ step: Int) -> Bool {
        guard Set(selection.matches.compactMap(\.display)).count > 1 else { return false }
        selection.moveDisplay(step)
        return true
    }

    func entry(_ id: Int?) -> WindowCatalog.Entry? { id.flatMap { entries[$0] } }
}

@MainActor
struct WindowSwitcherView: View {
    @ObservedObject var model: WindowSwitcherModel
    let choose: (Int) -> Void
    let grant: () -> Void
    @FocusState private var searchFocused: Bool

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 11) {
                Image(systemName: "macwindow.on.rectangle")
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(Color.accentColor)
                    .frame(width: 34, height: 34)
                    .background(Color.accentColor.opacity(0.13), in: RoundedRectangle(cornerRadius: 9))
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Window Switcher").font(.system(size: 16, weight: .semibold))
                    Text("Kit · Search across displays").font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
                if !model.loading && !model.needsPermission {
                    Text("\(model.selection.matches.count) windows")
                        .font(.system(.caption, design: .monospaced)).foregroundStyle(.secondary)
                }
            }
            .padding(.horizontal, 17)
            .frame(height: 60)

            if !model.needsPermission {
                HStack(spacing: 8) {
                    Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
                    TextField("Search window titles or apps", text: $model.query)
                        .textFieldStyle(.plain)
                        .focused($searchFocused)
                        .accessibilityIdentifier("KitWindowSearch")
                }
                .padding(9)
                .background(Color.secondary.opacity(0.12), in: RoundedRectangle(cornerRadius: 8))
                .padding(.horizontal, 17)
                .padding(.bottom, 11)
            }
            Divider()

            if model.needsPermission {
                VStack(spacing: 9) {
                    Image(systemName: "lock.shield").font(.title2).foregroundStyle(.secondary)
                    Text("Accessibility access required").font(.headline)
                    Text("Allow Kit in System Settings to list and focus windows.")
                        .font(.caption).foregroundStyle(.secondary)
                    Button("Grant Access", action: grant)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if model.loading {
                ProgressView("Finding windows…")
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if model.selection.matches.isEmpty {
                VStack(spacing: 5) {
                    Text(model.query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                         ? "No windows available" : "No matching windows")
                        .font(.headline)
                    Text("Open an app window or try a different search.")
                        .font(.caption).foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                results
            }

            Divider()
            HStack(spacing: 14) {
                hint("↑ ↓", "Windows")
                hint("← →", "Displays")
                hint("↵", "Switch")
                hint("esc", "Close")
                Spacer()
                hint("⌥ Tab", "Next")
            }
            .padding(.horizontal, 15)
            .frame(height: 37)
        }
        .background(.regularMaterial)
        .defaultFocus($searchFocused, true)
        .onAppear { if !model.needsPermission { searchFocused = true } }
        .accessibilityIdentifier("KitWindowSwitcher")
    }

    private var results: some View {
        ScrollViewReader { reader in
            ScrollView {
                VStack(alignment: .leading, spacing: 3) {
                    ForEach(model.displays, id: \.id) { display in
                        group(display.name, items: model.selection.matches.filter { $0.display == display.id })
                    }
                    group("Display unavailable", items: model.selection.matches.filter { $0.display == nil })
                }
                .padding(.horizontal, 9)
                .padding(.vertical, 7)
            }
            .onAppear {
                if let id = model.selection.selectedID { reader.scrollTo(id) }
            }
            .onChange(of: model.selection.selectedID) { id in
                if let id { reader.scrollTo(id) }
            }
        }
    }

    @ViewBuilder private func group(_ name: String, items: [WindowChoice]) -> some View {
        if !items.isEmpty {
            Label(name, systemImage: "display")
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(.secondary)
                .padding(.leading, 9)
                .padding(.vertical, 4)
                .accessibilityAddTraits(.isHeader)
            ForEach(items) { choice in
                let selected = model.selection.selectedID == choice.id
                Button { choose(choice.id) } label: {
                    HStack(spacing: 10) {
                        Image(systemName: model.entry(choice.id)?.icon ?? "macwindow")
                            .foregroundStyle(selected ? Color.accentColor : Color.secondary)
                            .accessibilityHidden(true)
                        VStack(alignment: .leading, spacing: 1) {
                            Text(choice.title).font(.system(size: 13, weight: .medium)).lineLimit(1)
                            Text(choice.application).font(.system(size: 11)).foregroundStyle(.secondary).lineLimit(1)
                        }
                        Spacer(minLength: 4)
                        if model.entry(choice.id)?.minimized == true {
                            Text("Minimized").font(.caption2).foregroundStyle(.secondary)
                        }
                    }
                    .padding(.horizontal, 9)
                    .frame(height: 39)
                    .background(selected ? Color.accentColor.opacity(0.17) : .clear,
                                in: RoundedRectangle(cornerRadius: 7))
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(selected ? .isSelected : [])
                .id(choice.id)
            }
        }
    }

    private func hint(_ key: String, _ label: String) -> some View {
        HStack(spacing: 4) {
            Text(key).font(.system(.caption2, design: .monospaced))
                .padding(.horizontal, 4).padding(.vertical, 2)
                .background(Color.secondary.opacity(0.11), in: RoundedRectangle(cornerRadius: 4))
            Text(label).font(.caption2).foregroundStyle(.secondary)
        }
        .accessibilityElement(children: .combine)
    }
}
