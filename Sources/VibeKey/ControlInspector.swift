import AppKit
import SwiftUI
import VibeKeyCore

extension DeviceControl {
    var symbol: String {
        switch self {
        case .mic: "mic.fill"
        case .check: "checkmark"
        case .cancel: "xmark"
        case .dialClick: "smallcircle.filled.circle"
        case .dialRight: "arrow.clockwise"
        case .dialLeft: "arrow.counterclockwise"
        }
    }

    var tint: Color {
        switch self {
        case .check: Palette.mint
        case .cancel: Palette.coral
        default: .primary
        }
    }

    var role: String {
        switch self {
        case .mic: "Key below the dial"
        case .check: "Key below the mic key"
        case .cancel: "Bottom key"
        case .dialClick: "Press the dial"
        case .dialRight: "Turn the dial clockwise, one step"
        case .dialLeft: "Turn the dial counter-clockwise, one step"
        }
    }
}

extension VibeKeyCore.Gesture {
    func title(for control: DeviceControl) -> String {
        switch (self, control) {
        case (.tap, .dialLeft), (.tap, .dialRight): "Each step"
        case (.tap, _): "Tap"
        case (.doubleTap, _): "Double-tap"
        case (.hold, _): "Hold"
        }
    }
}

struct InspectorView: View {
    @Bindable var model: ControlCenterModel

    var body: some View {
        let control = model.selected
        Form {
            Section {
                HStack(spacing: 12) {
                    Image(systemName: control.symbol)
                        .font(.system(size: 20, weight: .semibold))
                        .foregroundStyle(control.tint)
                        .frame(width: 40, height: 40)
                        .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(.quaternary))
                    VStack(alignment: .leading, spacing: 2) {
                        Text(control.title).font(.title2.weight(.semibold))
                        Text(control.role).foregroundStyle(.secondary)
                    }
                }
                .padding(.vertical, 4)
            }

            Section {
                SendsRow(model: model, control: control)
            } header: {
                Text("Device sends")
            } footer: {
                FooterText(control == .mic
                    ? "Stored on the VibeKey. This chord also reaches every app, " +
                        "which is how your dictation app's push-to-talk sees it."
                    : "Stored on the VibeKey. Keys that type nothing on their own (F13–F20) reach only VibeKey.")
            }

            Section {
                ForEach(model.gestures(for: control), id: \.self) { gesture in
                    GestureRow(model: model, control: control, gesture: gesture)
                }
            } header: {
                Text("VibeKey does")
            } footer: {
                FooterText(model.holdsKeystroke(control)
                    ? "The shortcut goes down when you press \(control.title) and up when you release it. " +
                        "It uses the whole press, so double-tap and hold are off."
                    : "Agent actions answer Claude Code and Codex command prompts in Rex. " +
                        "Any other prompt, like folder trust, is brought to the front, never answered blind.")
            }

            Section {
                Button("Open config.json") { NSWorkspace.shared.open(configURL) }
                    .buttonStyle(.link)
            }

            if let error = model.configError {
                Section {
                    Label(error, systemImage: "exclamationmark.octagon.fill").foregroundStyle(.red)
                }
            }
        }
        .formStyle(.grouped)
    }
}

struct SendsRow: View {
    @Bindable var model: ControlCenterModel
    let control: DeviceControl

    var body: some View {
        let state = model.writeStates[control] ?? .idle
        let draft = model.draft(for: control)
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 10) {
                KeyRecorder(model: model, target: .binding(control), text: draft)
                PresetMenu { model.drafts[control] = $0; model.writeStates[control] = .idle }
                Spacer()
                Button(state == .writing ? "Writing…" : "Write to Device") { model.write(control) }
                    .buttonStyle(.borderedProminent)
                    .disabled(state == .writing || draft.isEmpty || model.ulanziRunning || !model.connected)
                    .keyboardShortcut(.defaultAction)
            }
            Toggle("Keep config.json in sync", isOn: $model.syncConfig)
            switch state {
            case .idle, .writing:
                EmptyView()
            case let .done(message):
                Label(message, systemImage: "checkmark.circle.fill").foregroundStyle(Palette.mint)
            case let .failed(message):
                Label(message, systemImage: "xmark.octagon.fill").foregroundStyle(.red)
            }
        }
        .padding(.vertical, 4)
    }
}

/// Click, then press a key combination. Esc cancels.
struct KeyRecorder: View {
    @Bindable var model: ControlCenterModel
    let target: ControlCenterModel.RecordingTarget
    let text: String

    var body: some View {
        let isRecording = model.recording == target
        Button {
            isRecording ? model.stopRecording() : model.startRecording(target)
        } label: {
            Group {
                if isRecording {
                    Text(model.liveModifiers.isEmpty ? "Press keys…" : KeyLabel.symbols(modifierText + "+…"))
                        .foregroundStyle(Color.accentColor)
                } else {
                    Text(text.isEmpty ? "Click to record" : KeyLabel.symbols(text))
                        .foregroundStyle(text.isEmpty ? .secondary : .primary)
                }
            }
            .font(.system(size: 15, weight: .semibold, design: .monospaced))
            .frame(minWidth: 150)
            .padding(.horizontal, 12)
            .padding(.vertical, 7)
            .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(.background))
            .overlay {
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .strokeBorder(isRecording ? Color.accentColor : Color.secondary.opacity(0.3),
                                  lineWidth: isRecording ? 2 : 1)
            }
        }
        .buttonStyle(.plain)
        .help(isRecording ? "Press a key combination, or Esc to cancel" : "Click, then press keys")
        .accessibilityLabel(isRecording ? "Recording keys" : "Key binding \(text)")
    }

    private var modifierText: String {
        var parts: [String] = []
        if model.liveModifiers.contains(.function) { parts.append("fn") }
        if model.liveModifiers.contains(.control) { parts.append("ctrl") }
        if model.liveModifiers.contains(.option) { parts.append("option") }
        if model.liveModifiers.contains(.shift) { parts.append("shift") }
        if model.liveModifiers.contains(.command) { parts.append("cmd") }
        return parts.joined(separator: "+")
    }
}

/// Keys that can't be recorded (Esc) and the inert F-keys, one click away.
struct PresetMenu: View {
    let choose: (String) -> Void

    var body: some View {
        Menu {
            Section("Inert keys") {
                ForEach(13...20, id: \.self) { number in Button("F\(number)") { choose("f\(number)") } }
            }
            Section("Typing keys") {
                Button("Return") { choose("return") }
                Button("Escape") { choose("escape") }
                Button("Space") { choose("space") }
                Button("⌃⌥ Space (dictation)") { choose("ctrl+option+space") }
            }
        } label: {
            Text("Common Keys")
        }
        .menuStyle(.borderlessButton)
        .fixedSize()
        .help("Common keys")
    }
}

struct GestureRow: View {
    @Bindable var model: ControlCenterModel
    let control: DeviceControl
    let gesture: VibeKeyCore.Gesture
    @State private var command = ""

    private enum Choice: Hashable { case none, agent(AgentCommand), keystroke, holdKeystroke, shell }

    var body: some View {
        let action = model.actions[control]?[gesture]
        VStack(alignment: .leading, spacing: 8) {
            Picker(gesture.title(for: control),
                   selection: Binding(get: { choice(action) }, set: { apply($0, current: action) })) {
                Text("Nothing").tag(Choice.none)
                Divider()
                ForEach(AgentCommand.allCases, id: \.self) { Text($0.summary).tag(Choice.agent($0)) }
                Divider()
                Text("Press a shortcut…").tag(Choice.keystroke)
                if gesture == .tap, control.gestures.count > 1 {
                    Text("Hold a shortcut while pressed…").tag(Choice.holdKeystroke)
                }
                Text("Run a shell command…").tag(Choice.shell)
            }
            switch action {
            case let .keystroke(keystroke):
                shortcutRow(keystroke, target: .keystroke(control, gesture))
            case let .holdKeystroke(keystroke):
                shortcutRow(keystroke, target: .holdKeystroke(control))
            case let .shell(current):
                TextField("Command", text: $command, prompt: Text("rex focus next --wrap"))
                    .font(.system(.body, design: .monospaced))
                    .onAppear { command = current }
                    .onChange(of: current) { command = current }
                    .onSubmit {
                        if !command.isEmpty { model.setAction(.shell(command), for: control, gesture: gesture) }
                    }
            default:
                EmptyView()
            }
        }
    }

    private func shortcutRow(_ keystroke: Keystroke, target: ControlCenterModel.RecordingTarget) -> some View {
        HStack {
            Text("Shortcut").foregroundStyle(.secondary)
            Spacer()
            KeyRecorder(model: model, target: target,
                        text: Keystroke.describe(keyCode: keystroke.keyCode, modifiers: keystroke.modifiers) ?? "")
        }
    }

    private func choice(_ action: Action?) -> Choice {
        switch action {
        case .none: .none
        case let .agent(command, _): .agent(command)
        case .keystroke: .keystroke
        case .holdKeystroke: .holdKeystroke
        case .shell: .shell
        }
    }

    private func apply(_ choice: Choice, current: Action?) {
        switch choice {
        case .none: model.setAction(nil, for: control, gesture: gesture)
        case let .agent(command):
            // Keep the action's agent scope; new agent actions follow the applied preset's scope.
            let app: String? = if case let .agent(_, app) = current { app } else { model.presetApp }
            model.setAction(.agent(command, app: app), for: control, gesture: gesture)
        case .keystroke:
            if case .keystroke = current { return }
            model.startRecording(.keystroke(control, gesture))
        case .holdKeystroke:
            if case .holdKeystroke = current { return }
            model.startRecording(.holdKeystroke(control))
        case .shell:
            if case .shell = current { return }
            model.setAction(.shell("rex focus next --wrap"), for: control, gesture: gesture)
        }
    }
}
