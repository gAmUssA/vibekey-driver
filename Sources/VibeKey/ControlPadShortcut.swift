import SwiftUI
import VibeKeyCore

struct PadShortcut: View {
    @Bindable var model: ControlCenterModel
    let control: DeviceControl

    private var draft: String { model.draft(for: control) }
    private var recording: Bool { model.recording == .binding(control) }
    private var state: ControlCenterModel.WriteState { model.writeStates[control] ?? .idle }
    private var changed: Bool { draft != (model.padBinding(control)?.text ?? "") }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Pad shortcut")
                .font(.title3.weight(.semibold))
                .accessibilityAddTraits(.isHeader)
            Text(instructions)
                .fixedSize(horizontal: false, vertical: true)
                .foregroundStyle(Color.editorDetail)
            HStack(spacing: 10) {
                recorder
                if !recording {
                    commonKeys
                    if changed {
                        Button("Revert") { choose(nil) }
                            .help("Discard the pending pad shortcut")
                    }
                }
            }
            .disabled(model.busy)
            HStack {
                Toggle("Keep config.json in sync", isOn: $model.syncConfig)
                    .disabled(model.busy || recording)
                Spacer()
                Button(state == .writing ? "Writing…" : "Write to Device") { model.write(control) }
                    .disabled(!model.canWrite || draft.isEmpty)
                    .help("Store this shortcut on the \(control.title) control")
            }
            if model.ulanziRunning {
                HStack {
                    Label("Quit Ulanzi Studio before writing to the pad.", systemImage: "exclamationmark.triangle")
                    Spacer()
                    Button("Quit Ulanzi Studio") { model.quitUlanziStudio() }
                }
            } else if !model.inputAvailable {
                Label(model.statusText, systemImage: "keyboard")
            } else if !model.connected {
                Label("Connect the USB receiver to write to the pad.", systemImage: "cable.connector")
            }
            switch state {
            case .idle, .writing:
                EmptyView()
            case let .done(message):
                Label(message, systemImage: "checkmark.circle")
            case let .failed(message):
                Label(message, systemImage: "exclamationmark.triangle")
            }
            if model.padOverrides[control] != nil {
                HStack {
                    if let expected = model.bindings[control]?.text {
                        Text("Mac actions still listen for \(KeyLabel.symbols(expected)).")
                    } else {
                        Text("Mac actions have no matching key.")
                    }
                    Spacer()
                    Button("Sync to Mac") { model.syncToMac(control) }
                        .disabled(model.busy || recording || changed)
                        .help("Update config.json without writing to the pad")
                }
            }
        }
    }

    private var instructions: String {
        if !model.syncConfig {
            return "Writing changes only the pad. Turn on sync to update config.json with each write."
        }
        if control == .mic && model.actions[control]?.isEmpty != false {
            return "Use your dictation app’s shortcut here. Click the keys to record a new shortcut."
        }
        return "The pad sends these keys to the active app. " +
            "Click the keys to record, or choose F13–F20 to avoid typing text."
    }

    private var recorder: some View {
        Button {
            if recording { model.stopRecording() } else { model.startRecording(.binding(control)) }
        } label: {
            Group {
                if recording {
                    RecordingPrompt(modifiers: model.liveModifiers)
                } else if draft.isEmpty {
                    Text("Record Shortcut")
                } else {
                    ShortcutKeycaps(text: draft)
                }
            }
            .frame(maxWidth: .infinity, minHeight: 42)
            .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 8))
            .overlay(RoundedRectangle(cornerRadius: 8)
                .strokeBorder(recording ? Color.accentColor : .primary.opacity(0.18), lineWidth: recording ? 2 : 1))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(recording ? "Stop recording" : "Record a shortcut for the pad")
        .accessibilityLabel(recording ? "Stop recording" : "Record pad shortcut")
        .accessibilityValue(recording ? "Press keys or Escape to cancel" : draft)
    }

    private var commonKeys: some View {
        Menu("Common Keys") {
            Section("Function keys") {
                ForEach(13...20, id: \.self) { number in
                    Button("F\(number)") { choose("f\(number)") }
                }
            }
            Divider()
            Button("Return") { choose("return") }
            Button("Escape") { choose("escape") }
            Button("Space") { choose("space") }
            Button("Dictation   ⌃⌥ Space") { choose("ctrl+option+space") }
        }
        .fixedSize()
        .help("Choose a pad shortcut")
    }

    private func choose(_ text: String?) {
        model.drafts[control] = text
        model.writeStates[control] = .idle
    }
}
