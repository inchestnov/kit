import AppKit
import Carbon
import KitCore
import SwiftUI

final class HistoryPanel: NSPanel {
    var onKey: ((Int, Bool) -> Bool)?
    var onLostFocus: (() -> Void)?
    var onActions: (() -> Void)?
    var shouldFocusSearch: (() -> Bool)?

    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { true }

    override func sendEvent(_ event: NSEvent) {
        if event.type == .keyDown {
            focusSearch()
            let key = Int(event.keyCode)
            let modifiers = event.modifierFlags.intersection([.command, .option, .control, .shift])
            if modifiers == .option, [kVK_Return, kVK_ANSI_KeypadEnter].contains(key), let onActions {
                if !event.isARepeat { onActions() }
                return
            }
            // Preserve text editing shortcuts and input method candidate navigation.
            if !modifiers.isEmpty || (firstResponder as? NSTextView)?.hasMarkedText() == true {
                super.sendEvent(event)
                return
            }
            if event.isARepeat, [kVK_Return, kVK_ANSI_KeypadEnter, kVK_Escape].contains(key) { return }
            let editingSearch = (firstResponder as? NSTextView)?.isFieldEditor == true
            if onKey?(Int(event.keyCode), editingSearch) == true { return }
        }
        super.sendEvent(event)
    }

    override func becomeKey() {
        super.becomeKey()
        DispatchQueue.main.async { [weak self] in self?.focusSearch() }
    }

    func focusSearch() {
        guard shouldFocusSearch?() != false, isVisible, isKeyWindow, let contentView,
              let field = searchField(in: contentView) else { return }
        if let editor = field.currentEditor(), firstResponder === editor { return }
        makeFirstResponder(field)
    }

    private func searchField(in view: NSView) -> NSTextField? {
        guard !view.isHiddenOrHasHiddenAncestor else { return nil }
        if let field = view as? NSTextField, field.isEditable, field.isEnabled { return field }
        for child in view.subviews {
            if let field = searchField(in: child) { return field }
        }
        return nil
    }

    override func resignKey() {
        super.resignKey()
        onLostFocus?()
    }
}

final class PickerModel: ObservableObject {
    enum Mode: Equatable { case list, actions, preview(String) }
    @Published var entries: [ClipboardEntry] = []
    @Published var selected = 0
    @Published var query = "" {
        didSet { selected = 0; mode = .list; formatError = nil }
    }
    @Published var mode: Mode = .list
    @Published var action = 0
    @Published var focusSearch = true
    @Published var warning: String?
    @Published var formatError: String?

    var results: [ClipboardEntry] {
        entries.filter { query.isEmpty || $0.text.localizedCaseInsensitiveContains(query) }
    }
    var selectedEntry: ClipboardEntry? {
        let rows = results
        return rows.indices.contains(selected) ? rows[selected] : nil
    }

    func move(_ step: Int) {
        if mode == .actions { action = min(max(action + step, 0), 1); return }
        guard mode == .list, !results.isEmpty else { return }
        selected = min(max(selected + step, 0), results.count - 1)
        formatError = nil
    }

    func openActions() {
        guard selectedEntry != nil, mode == .list else { return }
        focusSearch = false
        formatError = nil
        action = 0
        mode = .actions
    }

    func cancelAction() {
        mode = .list
        formatError = nil
        focusSearch = true
    }

    func previewJSON() {
        guard let entry = selectedEntry else { return }
        do {
            mode = .preview(try JSONFormatter.format(entry.text))
            formatError = nil
        } catch {
            mode = .list
            formatError = "Invalid JSON. Check the text and try again."
        }
        focusSearch = mode == .list
    }

    func refresh(_ updated: [ClipboardEntry], keeping id: UUID) {
        entries = updated
        selected = results.firstIndex(where: { $0.id == id }) ?? 0
        cancelAction()
    }
}

private struct SelectedRowBounds: PreferenceKey {
    static var defaultValue: Anchor<CGRect>?
    static func reduce(value: inout Anchor<CGRect>?, nextValue: () -> Anchor<CGRect>?) {
        value = nextValue() ?? value
    }
}

struct HistoryView: View {
    @ObservedObject var model: PickerModel
    let choose: (Int) -> Void
    let performAction: (Int) -> Void
    @FocusState private var searchFocused: Bool

    private func preview(_ text: String) -> String {
        let short = String(text.prefix(220))
        let oneLine = short.replacingOccurrences(of: "\r\n", with: " ↵ ")
            .replacingOccurrences(of: "\n", with: " ↵ ")
            .replacingOccurrences(of: "\r", with: " ↵ ")
            .replacingOccurrences(of: "\t", with: "    ")
        return oneLine.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "Whitespace" : oneLine
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 12) {
                Image(systemName: "clipboard")
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(Color.accentColor)
                    .frame(width: 34, height: 34)
                    .background(Color.accentColor.opacity(0.13), in: RoundedRectangle(cornerRadius: 9))
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Clipboard History").font(.system(size: 16, weight: .semibold))
                    Text("Kit · Stored on this Mac").font(.system(size: 11)).foregroundStyle(.secondary)
                }
                Spacer()
                Text("\(model.entries.filter { !$0.isPinned }.count) / \(ClipboardHistory.limit) recent")
                    .font(.system(size: 11, weight: .medium, design: .monospaced))
                    .foregroundStyle(.secondary)
            }
            .padding(.horizontal, 17)
            .frame(height: 65)

            Divider()
            if let warning = model.warning { message(warning) }
            if let error = model.formatError { message(error) }

            if case let .preview(text) = model.mode {
                HStack {
                    Label("JSON preview", systemImage: "curlybraces")
                        .font(.system(size: 13, weight: .semibold))
                    Spacer()
                    Button("Back") { model.cancelAction() }.buttonStyle(.plain)
                }.padding(17)
                GeometryReader { geometry in
                    ScrollView([.horizontal, .vertical]) {
                        Text(text).font(.system(size: 12, design: .monospaced))
                            .textSelection(.enabled).multilineTextAlignment(.leading)
                            .padding(17)
                            .frame(minWidth: geometry.size.width, minHeight: geometry.size.height,
                                   alignment: .topLeading)
                    }
                }
                .accessibilityIdentifier("KitJSONPreview")
            } else {
                HStack(spacing: 8) {
                    Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
                    TextField("Search clips", text: $model.query)
                        .textFieldStyle(.plain).focused($searchFocused)
                        .accessibilityIdentifier("KitHistorySearch")
                    if !model.query.isEmpty {
                        Button { model.query = ""; model.focusSearch = true } label: {
                            Image(systemName: "xmark.circle.fill").foregroundStyle(.secondary)
                        }.buttonStyle(.plain).accessibilityLabel("Clear search")
                    }
                }
                .padding(10).background(Color.secondary.opacity(0.08), in: RoundedRectangle(cornerRadius: 7))
                .padding(.horizontal, 12).padding(.vertical, 9)
                .disabled(model.mode == .actions)

                if model.results.isEmpty {
                    VStack(spacing: 6) {
                        Image(systemName: model.query.isEmpty ? "doc.on.clipboard" : "magnifyingglass")
                            .font(.system(size: 24, weight: .light)).foregroundStyle(.secondary)
                        Text(model.query.isEmpty ? "No clips yet" : "No matching clips")
                            .font(.system(size: 13, weight: .semibold))
                        Text(model.query.isEmpty ? "Copy some text to see it here." : "Try another search.")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .accessibilityElement(children: .combine)
                } else {
                    results
                }
            }

            Divider()
            HStack(spacing: 12) {
                if case .preview = model.mode {
                    hint("↵", "Paste JSON")
                    hint("← / esc", "Back")
                } else if model.mode == .actions {
                    hint("↑ ↓", "Action")
                    hint("↵", "Apply")
                    hint("← / esc", "Back")
                } else {
                    hint("↑ ↓", "Navigate")
                    hint("⌥ ↵", "Actions")
                    hint("↵", "Paste")
                    hint("esc", "Close")
                }
                Spacer(minLength: 0)
                hint("⌥ Space", "Toggle")
            }
            .padding(.horizontal, 15).frame(height: 38)
        }
        .background(.regularMaterial)
        .accessibilityIdentifier("KitClipboardHistory")
        .defaultFocus($searchFocused, true)
        .onAppear {
            DispatchQueue.main.async {
                searchFocused = model.focusSearch
                (NSApp.keyWindow as? HistoryPanel)?.focusSearch()
            }
        }
        .onChange(of: model.focusSearch) { searchFocused = $0 }
        .onChange(of: searchFocused) { model.focusSearch = $0 }
    }

    private var results: some View {
        let rows = model.results
        return ScrollViewReader { reader in
            ScrollView {
                VStack(spacing: 2) {
                    ForEach(rows.indices, id: \.self) { i in
                        if i == 0 || rows[i].isPinned != rows[i - 1].isPinned {
                            Text(rows[i].isPinned ? "Pinned" : "Recent")
                                .font(.system(size: 11, weight: .semibold)).foregroundStyle(.secondary)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding(.horizontal, 9).padding(.top, 8).padding(.bottom, 4)
                        }
                        row(rows[i], index: i).id(rows[i].id)
                            .anchorPreference(key: SelectedRowBounds.self, value: .bounds) {
                                model.selected == i ? $0 : nil
                            }
                    }
                }.padding(.horizontal, 8).padding(.bottom, 7)
            }
            .onChange(of: model.selectedEntry?.id) { id in
                if let id { reader.scrollTo(id) }
            }
            .onChange(of: model.entries) { _ in
                if let id = model.selectedEntry?.id { reader.scrollTo(id) }
            }
            .onChange(of: model.query) { _ in
                if let id = model.selectedEntry?.id { reader.scrollTo(id, anchor: .top) }
            }
            .onAppear {
                if let id = model.selectedEntry?.id { reader.scrollTo(id, anchor: .top) }
            }
        }
        .overlayPreferenceValue(SelectedRowBounds.self) { anchor in
            if model.mode == .actions, let anchor {
                GeometryReader { geometry in
                    actionMenu
                        .frame(width: 218)
                        .position(x: geometry.size.width - 125,
                                  y: min(max(geometry[anchor].midY + 28, 48), geometry.size.height - 48))
                }
            }
        }
    }

    private var actionMenu: some View {
        VStack(spacing: 3) {
            actionButton(model.selectedEntry?.isPinned == true ? "Unpin" : "Pin", icon: "pin", index: 0)
            actionButton("Format as JSON…", icon: "curlybraces", index: 1)
        }
        .padding(5)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 9))
        .overlay(RoundedRectangle(cornerRadius: 9).strokeBorder(Color.secondary.opacity(0.3)))
        .shadow(color: .black.opacity(0.18), radius: 10, y: 4)
        .accessibilityIdentifier("KitClipActions")
    }

    private func actionButton(_ title: String, icon: String, index: Int) -> some View {
        Button { performAction(index) } label: {
            Label(title, systemImage: icon)
                .font(.system(size: 13))
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 9).frame(height: 30)
                .background(model.action == index ? Color.accentColor.opacity(0.16) : .clear,
                            in: RoundedRectangle(cornerRadius: 5))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(model.action == index ? .isSelected : [])
    }

    private func message(_ text: String) -> some View {
        Label(text, systemImage: "exclamationmark.triangle")
            .font(.caption).foregroundStyle(.secondary)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 17).padding(.top, 8)
    }

    private func row(_ entry: ClipboardEntry, index: Int) -> some View {
        let selected = model.selected == index
        let date = entry.copiedAt.formatted(date: .abbreviated, time: .shortened)
        return HStack(spacing: 0) {
            Button {
                guard model.mode == .list else { model.cancelAction(); return }
                choose(index)
            } label: {
                HStack(spacing: 9) {
                    Image(systemName: entry.isPinned ? "pin.fill" : "doc.text")
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(selected ? Color.accentColor : Color.secondary)
                        .accessibilityHidden(true)
                    Text(preview(entry.text))
                        .font(.system(size: 13, weight: selected ? .medium : .regular))
                        .lineLimit(1).truncationMode(.tail)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    Text(date).font(.system(size: 10, design: .monospaced))
                        .foregroundStyle(.secondary).fixedSize()
                }
                .frame(height: 34).contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            if selected {
                Button { model.openActions() } label: {
                    Image(systemName: "chevron.right").font(.system(size: 11, weight: .semibold))
                        .frame(width: 26, height: 34).contentShape(Rectangle())
                }.buttonStyle(.plain).accessibilityLabel("Actions")
            }
        }
        .padding(.horizontal, 9)
        .background(selected ? Color.accentColor.opacity(0.16) : .clear,
                    in: RoundedRectangle(cornerRadius: 7))
        .overlay {
            if selected {
                RoundedRectangle(cornerRadius: 7)
                    .strokeBorder(Color.accentColor.opacity(0.7), lineWidth: 1)
                    .allowsHitTesting(false)
            }
        }
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private func hint(_ key: String, _ label: String) -> some View {
        HStack(spacing: 4) {
            Text(key).font(.system(size: 10, weight: .semibold, design: .monospaced))
                .padding(.horizontal, 4).padding(.vertical, 2)
                .background(Color.secondary.opacity(0.10), in: RoundedRectangle(cornerRadius: 4))
            Text(label).font(.system(size: 10)).foregroundStyle(.secondary)
        }
        .accessibilityElement(children: .combine)
    }
}
