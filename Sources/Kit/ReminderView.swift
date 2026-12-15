import AppKit
import Carbon
import SwiftUI
import KitCore

final class ReminderWindow: NSWindow {
    var onSubmit: (() -> Void)?
    override func cancelOperation(_ sender: Any?) { close() }
    override func keyDown(with event: NSEvent) {
        if event.keyCode == UInt16(kVK_Escape) { close(); return }
        super.keyDown(with: event)
    }
}

struct ReminderView: View {
    @ObservedObject var service: ReminderService
    let list: Bool
    let close: () -> Void
    @State private var message = ""
    @State private var preset = ReminderPreset.m30
    @State private var custom = false
    @State private var date = Date().addingTimeInterval(1800)
    @State private var saving = false
    @FocusState private var textFocused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Label(list ? "Reminders" : "New reminder", systemImage: "bell")
                .font(.title2.bold())
            if list {
                if service.items.isEmpty { Text("No reminders").foregroundStyle(.secondary) }
                ScrollView {
                    VStack(alignment: .leading, spacing: 12) {
                        ForEach(service.items.sorted { $0.due < $1.due }) { item in
                            VStack(alignment: .leading, spacing: 6) {
                                Text(item.text).textSelection(.enabled)
                                Text(item.due.formatted(date: .abbreviated, time: .shortened))
                                    .font(.caption).foregroundStyle(.secondary)
                                HStack {
                                    if !Reminder.links(in: item.text).isEmpty {
                                        Button("Open link") { service.openLinks(item) }
                                    }
                                    Button("Snooze 15m") { Task { await service.snooze(item.id) } }
                                    Button("Done") { service.remove(item.id) }
                                }
                            }
                            Divider()
                        }
                    }
                }
            } else {
                TextEditor(text: $message)
                    .font(.body).focused($textFocused)
                    .frame(minHeight: 80, maxHeight: 110)
                    .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(.quaternary))
                    .accessibilityLabel("Reminder text")
                LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 3), spacing: 8) {
                    ForEach(ReminderPreset.allCases, id: \.self) { value in
                        Button {
                            preset = value
                            custom = false
                        } label: {
                            Text(value.rawValue).frame(maxWidth: .infinity, minHeight: 26)
                        }
                        .buttonStyle(.bordered)
                        .tint(!custom && preset == value ? .accentColor : .secondary)
                        .background(!custom && preset == value ? Color.accentColor.opacity(0.18) : Color.clear,
                                    in: RoundedRectangle(cornerRadius: 6))
                    }
                }
                Toggle("Custom date & time", isOn: $custom)
                if custom {
                    DatePicker("Remind at", selection: $date, in: Date()..., displayedComponents: [.date, .hourAndMinute])
                }
                Spacer(minLength: 0)
                HStack {
                    Button("Cancel", action: close).keyboardShortcut(.cancelAction)
                    Spacer()
                    Button("Create reminder") { submit() }
                        .keyboardShortcut(.return, modifiers: [.command])
                        .buttonStyle(.borderedProminent)
                        .disabled(saving || message.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
                Text("⌘ Return — Create · Esc — Cancel").font(.caption).foregroundStyle(.secondary)
            }
            if let error = service.error { Text(error).font(.caption).foregroundStyle(.red) }
        }
        .padding(22)
        .frame(minWidth: 400, minHeight: 400)
        .onAppear { if !list { textFocused = true } }
    }

    private func submit() {
        guard !saving else { return }
        saving = true
        Task {
            let ok = await service.add(text: message, due: custom ? date : preset.date(from: Date()))
            saving = false
            if ok && service.error == nil { close() }
            else if ok { message = "" }
        }
    }
}
