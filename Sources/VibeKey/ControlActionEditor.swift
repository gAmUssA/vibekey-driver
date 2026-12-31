import SwiftUI
import VibeKeyCore

struct ControlActionEditor: View {
    let model: ControlCenterModel
    @Bindable var draft: ControlActionDraft
    @FocusState private var typing: Bool

    private var recording: Bool {
        guard let target = draft.target else { return false }
        return model.recording == target
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 6) {
                Text(title).font(.title2.weight(.semibold))
                Text(context).foregroundStyle(Color.editorDetail).fixedSize(horizontal: false, vertical: true)
            }
            if let target = draft.target {
                shortcutInput(target)
            } else {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Shell command").font(.headline)
                    TextField("Shell command", text: $draft.text, axis: .vertical)
                        .lineLimit(2...6)
                        .font(.system(.body, design: .monospaced))
                        .textFieldStyle(.roundedBorder)
                        .focused($typing)
                    Text("VibeKey runs this in zsh when you use the gesture.")
                        .foregroundStyle(Color.editorDetail)
                }
            }
            if let error = draft.error {
                Label(error, systemImage: "exclamationmark.triangle")
                    .fixedSize(horizontal: false, vertical: true)
            }
            HStack {
                Spacer()
                Button("Cancel") { model.cancelEdit() }.keyboardShortcut(.cancelAction)
                Button("Save") { model.saveAction() }
                    .keyboardShortcut(.defaultAction)
                    .disabled(draft.action == nil || model.recording != nil)
            }
        }
        .frame(width: 388, alignment: .leading)
        .padding(22)
        .defaultFocus($typing, true)
        .onDisappear {
            if recording { model.stopRecording() }
        }
    }

    private var title: String {
        if draft.kind == .hold { return draft.control == .mic ? "Push to talk" : "Hold a shortcut" }
        return draft.kind == .shell ? "Run a command" : "Press a shortcut"
    }

    private var context: String {
        let control = draft.control
        if draft.kind == .hold {
            let replaces = !model.holdsKeystroke(control) && model.actions[control]?.isEmpty == false
            let warning = replaces ? " Saving replaces the other gestures on \(control.title)." : ""
            var hint = "VibeKey holds the shortcut until you release \(control.title)." + warning
            if control == .mic, let pad = model.padBinding(.mic)?.text, pad.contains("+") {
                hint += " The pad also sends \(KeyLabel.symbols(pad)). If both start dictation, " +
                    "choose an unused function key under Pad shortcut."
            }
            return hint
        }
        return "\(control.title) · \(draft.gesture.title(for: control))"
    }

    private func shortcutInput(_ target: ControlCenterModel.RecordingTarget) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Shortcut").font(.headline)
                Spacer()
                Button(recording ? "Stop Recording" : "Record Shortcut") {
                    typing = false
                    if recording { model.stopRecording() } else { model.startRecording(target) }
                }
            }
            TextField("Shortcut", text: $draft.text, prompt: Text("ctrl+option+space or fn"))
                .font(.system(.body, design: .monospaced))
                .textFieldStyle(.roundedBorder)
                .focused($typing)
                .disabled(recording)
                .onSubmit { model.saveAction() }
            Group {
                if recording {
                    RecordingPrompt(modifiers: model.liveModifiers)
                } else if let key = draft.shortcut, let value = key.spelling {
                    ShortcutKeycaps(text: value)
                } else if draft.text.isEmpty {
                    Text("Type a shortcut or record the keys you press.")
                } else {
                    Label("Check the key names. Try cmd+d or fn.", systemImage: "exclamationmark.triangle")
                }
            }
            .foregroundStyle(Color.editorDetail)
            .frame(minHeight: 26)
        }
    }
}

extension Keystroke {
    var spelling: String? { Self.describe(keyCode: keyCode, modifiers: modifiers) }
}

struct RecordingPrompt: View {
    let modifiers: ModifierSet

    var body: some View {
        HStack(spacing: 8) {
            Text(keys.isEmpty ? "Press keys…" : keys + " …")
                .font(.body.weight(.semibold))
                .foregroundStyle(.primary)
            Text("Esc cancels").foregroundStyle(Color.editorDetail)
        }
        .accessibilityElement(children: .combine)
    }

    private var keys: String {
        var parts = ""
        if modifiers.contains(.function) { parts += "fn " }
        if modifiers.contains(.control) { parts += "⌃" }
        if modifiers.contains(.option) { parts += "⌥" }
        if modifiers.contains(.shift) { parts += "⇧" }
        if modifiers.contains(.command) { parts += "⌘" }
        return parts
    }
}
