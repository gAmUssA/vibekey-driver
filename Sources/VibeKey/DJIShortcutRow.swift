import SwiftUI
import VibeKeyCore

struct DJIMicShortcutRow: View {
    let model: ControlCenterModel
    let gesture: DJIAction
    private var mic: DJIMicController { model.dji }
    private var shortcut: String { mic.profile[gesture] }
    private var title: String { mic.profile.title(for: gesture) }
    private var recording: Bool { model.recording == .djiShortcut(gesture) }
    @State private var typing = false
    @State private var hovering = false
    @FocusState private var focused: Bool

    var body: some View {
        Group {
            if mic.profile.mode == .dictationOnly {
                dictationEditor
            } else {
                actionRow
            }
        }
        .sheet(isPresented: $typing) { shortcutEditor }
    }

    private var dictationEditor: some View {
        VStack(spacing: 12) {
            Text("Dictation shortcut").font(.headline)
            Button(action: record) {
                VStack(spacing: 8) {
                    if recording {
                        Text(modifierHint).font(.title2).frame(height: 44)
                    } else {
                        ShortcutKeycaps(text: shortcut, large: true)
                    }
                    Text(recording ? "Press Esc to cancel" : "Click to record new keys")
                        .foregroundStyle(Color.djiDetail)
                }
                .padding(.vertical, 12)
                .padding(.horizontal, 22)
                .contentShape(Rectangle())
                .background(background, in: RoundedRectangle(cornerRadius: 9))
                .overlay {
                    if focused || recording {
                        RoundedRectangle(cornerRadius: 9).strokeBorder(Color.accentColor, lineWidth: 2)
                    }
                }
            }
            .buttonStyle(.plain)
            .focused($focused)
            .onHover { hovering = $0 }
            .accessibilityLabel("Record dictation shortcut")
            .accessibilityValue(recording ? modifierHint : shortcut)
            HStack {
                Button("Type Shortcut…") { beginTyping() }
                Menu("Presets") { commonKeys }.fixedSize()
            }
            Text("Match the toggle shortcut in your dictation app.")
                .font(.callout).foregroundStyle(Color.djiDetail)
        }
        .padding(.vertical, 26)
        .frame(maxWidth: .infinity)
        .disabled(mic.enabled)
    }

    private var actionRow: some View {
        HStack(spacing: 6) {
            Button(action: record) {
                HStack(spacing: 9) {
                    if mic.profile.mode == .timedSelector, let index = mic.profile.actions.firstIndex(of: gesture) {
                        Text("Beat \(index + 1)").foregroundStyle(Color.djiDetail).monospacedDigit()
                    }
                    Text(title).fontWeight(.medium)
                    Spacer(minLength: 4)
                    if recording {
                        Text(modifierHint).fontWeight(.medium)
                    } else if shortcut.isEmpty {
                        Text("Set shortcut…").foregroundStyle(Color.djiDetail)
                    } else {
                        ShortcutKeycaps(text: shortcut)
                    }
                }
                .padding(.horizontal, 7)
                .frame(minHeight: 40)
                .contentShape(Rectangle())
                .background(background, in: RoundedRectangle(cornerRadius: 7))
                .overlay {
                    if focused || recording {
                        RoundedRectangle(cornerRadius: 7).strokeBorder(Color.accentColor, lineWidth: 2)
                    }
                }
            }
            .buttonStyle(.plain)
            .focused($focused)
            .onHover { hovering = $0 }
            .accessibilityLabel("Record \(title.lowercased()) shortcut")
            .accessibilityValue(recording ? modifierHint : shortcut.isEmpty ? "No action" : shortcut)
            .help(recording ? "Press keys or Esc to cancel" : "Record a shortcut for \(title.lowercased())")
            presets
        }
        .padding(.vertical, 2)
        .disabled(mic.enabled)
    }

    private func record() {
        if recording { model.stopRecording() } else { model.startRecording(.djiShortcut(gesture)) }
    }

    private var background: Color {
        if recording { return Color.accentColor.opacity(0.1) }
        return hovering ? Color.primary.opacity(0.055) : .clear
    }

    private var modifierHint: String {
        var keys = ""
        if model.liveModifiers.contains(.control) { keys += "⌃" }
        if model.liveModifiers.contains(.option) { keys += "⌥" }
        if model.liveModifiers.contains(.shift) { keys += "⇧" }
        if model.liveModifiers.contains(.command) { keys += "⌘" }
        return keys.isEmpty ? "Press keys…" : keys + " …"
    }

    private var presets: some View {
        Menu {
            Button("Type Shortcut…") { beginTyping() }
            if gesture.optional {
                Button("Clear Shortcut") { set("") }.disabled(shortcut.isEmpty)
            }
            Divider()
            if gesture == .send { Button("Return ↩") { set("return") } }
            commonKeys
        } label: {
            Image(systemName: "chevron.down")
                .accessibilityLabel("Options for \(title.lowercased())")
                .frame(width: 24, height: 26)
                .contentShape(Rectangle())
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .fixedSize()
        .help("Type a shortcut or choose a preset")
        .accessibilityLabel("Options for \(title.lowercased())")
    }

    @ViewBuilder private var commonKeys: some View {
        Button("Dictation   ⌃⌥ Space") { set(DJIMicProfile.defaultShortcut) }
        Button("⌃⌥ D") { set("ctrl+option+d") }
        Button("Undo   ⌘ Z") { set("cmd+z") }
        Button("Redo   ⇧⌘ Z") { set("shift+cmd+z") }
        Menu("Function Keys") {
            ForEach(1...20, id: \.self) { number in
                Button("F\(number)") { set("f\(number)") }
            }
        }
    }

    private func beginTyping() {
        model.stopRecording()
        typing = true
    }

    private func set(_ key: String) {
        model.stopRecording()
        mic.setShortcut(key, for: gesture)
    }

    private var shortcutEditor: some View {
        let label = gesture == .single && mic.profile.mode != .multiTap ? "Dictation" : title
        return DJIShortcutEditor(title: label, gesture: gesture, saved: shortcut) { set($0) }
    }
}

struct DJIShortcutDraft {
    let gesture: DJIAction
    let saved: String
    var text: String

    init(_ gesture: DJIAction, saved: String) {
        self.gesture = gesture
        self.saved = saved
        text = saved
    }

    var preview: String? { DJIMicProfile.shortcut(text, for: gesture) }

    var canSave: Bool {
        if text.isEmpty { return gesture.optional && !saved.isEmpty }
        guard let preview else { return false }
        return preview != saved
    }

    var defaultValue: String {
        switch gesture {
        case .send: "return"
        case .undo: "cmd+z"
        default: DJIMicProfile.defaultShortcut
        }
    }

    mutating func reset() { text = defaultValue }
}

private struct DJIShortcutEditor: View {
    let title: String
    let save: (String) -> Void
    @State private var draft: DJIShortcutDraft
    @FocusState private var editing: Bool
    @Environment(\.dismiss) private var dismiss

    init(title: String, gesture: DJIAction, saved: String, save: @escaping (String) -> Void) {
        self.title = title
        self.save = save
        _draft = State(initialValue: DJIShortcutDraft(gesture, saved: saved))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("\(title) shortcut").font(.headline)
            TextField(draft.gesture == .send ? "cmd+return" : "ctrl+option+space", text: $draft.text)
                .textFieldStyle(.roundedBorder)
                .accessibilityLabel("\(title) shortcut")
                .focused($editing)
                .onSubmit { submit() }
            if let preview = draft.preview {
                ShortcutKeycaps(text: preview)
            } else {
                Text(hint).foregroundStyle(Color.djiDetail).fixedSize(horizontal: false, vertical: true)
            }
            HStack {
                if draft.gesture.optional {
                    Button("Clear") { draft.text = "" }.disabled(draft.text.isEmpty)
                } else {
                    Button("Reset") { draft.reset() }.disabled(draft.text == draft.defaultValue)
                }
                Spacer()
                Button("Cancel") { dismiss() }.keyboardShortcut(.cancelAction)
                Button("Save") { submit() }
                    .keyboardShortcut(.defaultAction)
                    .disabled(!draft.canSave)
            }
        }
        .frame(width: 328)
        .padding(20)
        .defaultFocus($editing, true)
    }

    private func submit() {
        guard draft.canSave else { return }
        save(draft.text)
        dismiss()
    }

    private var hint: String {
        if draft.text.isEmpty && draft.canSave { return "Save to remove this shortcut." }
        if draft.gesture == .send { return "Use return, a function key, or a shortcut like cmd+return." }
        return "Combine a key with Control, Option or Command, or use F1 to F20. Try ctrl+option+d."
    }
}
