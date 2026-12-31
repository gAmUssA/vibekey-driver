import AppKit
import SwiftUI
import VibeKeyCore

extension DeviceControl {
    var heading: String {
        switch self {
        case .mic, .check, .cancel: "\(title) button"
        case .dialClick: "Dial press"
        case .dialRight: "Turn dial right"
        case .dialLeft: "Turn dial left"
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
    private var control: DeviceControl { model.selected }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                HStack {
                    Text(control.heading)
                        .font(.title.weight(.semibold))
                        .accessibilityAddTraits(.isHeader)
                    Spacer()
                    Button("Open Config") { NSWorkspace.shared.open(configURL) }
                        .help("Open config.json in its default editor")
                }
                if let error = model.configError {
                    Label(error, systemImage: "exclamationmark.triangle")
                }
                if let progress = model.presetProgress {
                    HStack {
                        if model.installingPreset { ProgressView().controlSize(.small) }
                        Text(progress)
                        Spacer()
                        if !model.installingPreset {
                            Button("Dismiss") { model.presetProgress = nil }
                        }
                    }
                }
                MacActions(model: model, control: control)
                    .disabled(model.busy || model.recording != nil)
                Divider()
                PadShortcut(model: model, control: control)
            }
            .frame(maxWidth: 620, alignment: .leading)
            .padding(26)
            .frame(maxWidth: .infinity)
        }
        .sheet(item: $model.actionDraft) { draft in
            ControlActionEditor(model: model, draft: draft)
        }
    }
}

private struct MacActions: View {
    let model: ControlCenterModel
    let control: DeviceControl
    private var held: Bool { model.holdsKeystroke(control) }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Mac actions").font(.title3.weight(.semibold)).accessibilityAddTraits(.isHeader)
                Spacer()
                if control.gestures.count > 1 && !held {
                    Button(control == .mic ? "Set Up Push to Talk…" : "Hold a Shortcut…") {
                        model.edit(.hold, for: control, gesture: .tap)
                    }
                        .help("Keep a push-to-talk key down until you release \(control.title)")
                }
            }
            if model.actionsPaused {
                Label("Actions are paused. Uncheck Pause Key Actions in the menu bar to resume.",
                      systemImage: "pause.circle")
            }
            VStack(spacing: 0) {
                ForEach(model.gestures(for: control), id: \.self) { gesture in
                    if gesture != .tap { Divider() }
                    GestureRow(model: model, control: control, gesture: gesture)
                }
            }
            .padding(.horizontal, 14)
            .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 9))
            .overlay(RoundedRectangle(cornerRadius: 9).strokeBorder(.primary.opacity(0.12)))
            Text(help).foregroundStyle(Color.editorDetail).fixedSize(horizontal: false, vertical: true)
        }
    }

    private var help: String {
        if held {
            return "The shortcut stays down while you press \(control.title). " +
                "Choose No Action to set up separate gestures again."
        }
        if model.actions[control]?.values.contains(where: { if case .agent = $0 { true } else { false } }) == true {
            return "VibeKey answers command prompts in Rex. It brings other prompts to the front for you to review."
        }
        if control == .mic && model.actions[control]?.isEmpty != false {
            return "If your dictation app already uses the pad shortcut, leave these actions off."
        }
        return "These actions run on this Mac while VibeKey is open."
    }
}

private struct GestureRow: View {
    let model: ControlCenterModel
    let control: DeviceControl
    let gesture: VibeKeyCore.Gesture
    private var action: Action? { model.actions[control]?[gesture] }
    private var title: String { model.holdsKeystroke(control) ? "While pressed" : gesture.title(for: control) }

    var body: some View {
        HStack(spacing: 10) {
            Text(title).fixedSize()
            Spacer(minLength: 0)
            switch action {
            case let .keystroke(key):
                shortcutButton(key, kind: .shortcut)
            case let .holdKeystroke(key):
                shortcutButton(key, kind: .hold)
            case let .shell(command):
                Button { model.edit(.shell, for: control, gesture: gesture) } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "terminal")
                        Text(command).font(.system(.body, design: .monospaced))
                            .lineLimit(1).truncationMode(.middle)
                    }
                }
                .buttonStyle(.borderless)
                .foregroundStyle(.primary)
                .accessibilityLabel("Edit command for \(title.lowercased())")
                .accessibilityValue(command)
                .help(command)
            default:
                EmptyView()
            }
            actionMenu
        }
        .frame(minHeight: 44)
    }

    private func shortcutButton(_ key: Keystroke, kind: ControlActionDraft.Kind) -> some View {
        Button { model.edit(kind, for: control, gesture: gesture) } label: {
            ShortcutKeycaps(text: key.spelling ?? "")
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Edit shortcut for \(title.lowercased())")
        .accessibilityValue(key.spelling ?? "")
        .help("Edit shortcut")
    }

    private var actionMenu: some View {
        Menu {
            Button("No Action") { model.setAction(nil, for: control, gesture: gesture) }
            Divider()
            Button("Press a Shortcut…") { model.edit(.shortcut, for: control, gesture: gesture) }
            if model.holdsKeystroke(control) {
                Button("Edit Held Shortcut…") { model.edit(.hold, for: control, gesture: gesture) }
            }
            Button("Run a Shell Command…") { model.edit(.shell, for: control, gesture: gesture) }
            Section(scope.map { "\(AgentApps.title($0)) in Rex" } ?? "Agents in Rex") {
                ForEach(AgentCommand.allCases, id: \.self) { command in
                    Button(command.summary) {
                        model.setAction(.agent(command, app: scope), for: control, gesture: gesture)
                    }
                }
            }
        } label: {
            switch action {
            case let .agent(command, _): Text(command.summary)
            case .none: Text("No Action").foregroundStyle(Color.editorDetail)
            default: Text("Change")
            }
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.visible)
        .fixedSize()
        .help(model.holdsKeystroke(control) ? "Change the held action" : "Choose an action for \(title.lowercased())")
        .accessibilityLabel("\(title) action")
        .accessibilityValue(action.map(ActionSummary.text) ?? "No Action")
    }

    private var scope: String? {
        if case let .agent(_, app) = action { return app }
        return model.presetApp
    }
}
