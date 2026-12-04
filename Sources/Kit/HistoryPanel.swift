import AppKit
import Carbon
import KitCore
import SwiftUI

final class HistoryPanel: NSPanel {
    var onMove: ((Int) -> Void)?
    var onPaste: (() -> Void)?
    var onDismiss: (() -> Void)?
    var onLostFocus: (() -> Void)?

    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { true }

    override func sendEvent(_ event: NSEvent) {
        if event.type == .keyDown {
            switch Int(event.keyCode) {
            case kVK_UpArrow: onMove?(-1); return
            case kVK_DownArrow: onMove?(1); return
            case kVK_Return, kVK_ANSI_KeypadEnter:
                if !event.isARepeat { onPaste?() }
                return
            case kVK_Escape: onDismiss?(); return
            default: break
            }
        }
        super.sendEvent(event)
    }

    override func resignKey() {
        super.resignKey()
        onLostFocus?()
    }
}

final class PickerModel: ObservableObject {
    @Published var entries: [ClipboardEntry] = []
    @Published var selected = 0
    @Published var warning: String?

    func move(_ step: Int) {
        guard !entries.isEmpty else { return }
        selected = min(max(selected + step, 0), entries.count - 1)
    }
}

struct HistoryView: View {
    @ObservedObject var model: PickerModel
    let choose: (Int) -> Void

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
                Text("\(model.entries.count) / \(ClipboardHistory.limit)")
                    .font(.system(size: 11, weight: .medium, design: .monospaced))
                    .foregroundStyle(.secondary)
            }
            .padding(.horizontal, 17)
            .frame(height: 65)

            Divider()
            if let warning = model.warning {
                Label(warning, systemImage: "exclamationmark.triangle")
                    .font(.caption).foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 17).padding(.top, 8)
            }

            if model.entries.isEmpty {
                VStack(spacing: 6) {
                    Image(systemName: "doc.on.clipboard")
                        .font(.system(size: 24, weight: .light)).foregroundStyle(.secondary)
                    Text("No clips yet").font(.system(size: 13, weight: .semibold))
                    Text("Copy some text to see it here.").font(.caption).foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .accessibilityElement(children: .combine)
            } else {
                ScrollViewReader { reader in
                    ScrollView {
                        VStack(spacing: 2) {
                            ForEach(model.entries.indices, id: \.self) { i in
                                row(model.entries[i], index: i).id(i)
                            }
                        }
                        .padding(.horizontal, 8)
                        .padding(.vertical, 7)
                    }
                    .onChange(of: model.selected) { value in reader.scrollTo(value) }
                    .onAppear { reader.scrollTo(model.selected, anchor: .top) }
                }
            }

            Divider()
            HStack(spacing: 15) {
                hint("↑ ↓", "Navigate")
                hint("↵", "Paste")
                hint("esc", "Close")
                Spacer()
                hint("⌥ Space", "Toggle")
            }
            .padding(.horizontal, 15)
            .frame(height: 38)
        }
        .background(.regularMaterial)
        .accessibilityIdentifier("KitClipboardHistory")
    }

    private func row(_ entry: ClipboardEntry, index: Int) -> some View {
        let selected = model.selected == index
        let date = entry.copiedAt.formatted(date: .abbreviated, time: .shortened)
        return Button {
            choose(index)
        } label: {
            HStack(spacing: 9) {
                Image(systemName: "doc.text")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(selected ? Color.accentColor : Color.secondary)
                    .accessibilityHidden(true)
                Text(preview(entry.text))
                    .font(.system(size: 13, weight: selected ? .medium : .regular))
                    .lineLimit(1)
                    .truncationMode(.tail)
                    .frame(maxWidth: .infinity, alignment: .leading)
                Text(date)
                    .font(.system(size: 10, design: .monospaced))
                    .foregroundStyle(.secondary).fixedSize()
            }
            .padding(.horizontal, 9)
            .frame(height: 34)
            .background(selected ? Color.accentColor.opacity(0.16) : .clear,
                        in: RoundedRectangle(cornerRadius: 7))
            .overlay {
                if selected {
                    RoundedRectangle(cornerRadius: 7)
                        .strokeBorder(Color.accentColor.opacity(0.7), lineWidth: 1)
                        .allowsHitTesting(false)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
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
