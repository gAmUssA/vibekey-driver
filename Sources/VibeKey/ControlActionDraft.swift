import Foundation
import Observation
import VibeKeyCore

/// A Mac action is inert until Save, even when a new held key would replace three gestures.
@MainActor @Observable
final class ControlActionDraft: Identifiable {
    enum Kind { case shortcut, hold, shell }

    let kind: Kind
    let control: DeviceControl
    let gesture: Gesture
    var text: String
    var error: String?

    init(_ kind: Kind, control: DeviceControl, gesture: Gesture, current: Action?) {
        self.kind = kind
        self.control = control
        self.gesture = gesture
        switch (kind, current) {
        case let (.shell, .shell(command)):
            text = command
        case let (.shortcut, .keystroke(key)), let (.hold, .holdKeystroke(key)):
            text = Keystroke.describe(keyCode: key.keyCode, modifiers: key.modifiers) ?? ""
        default:
            text = ""
        }
    }

    var target: ControlCenterModel.RecordingTarget? {
        switch kind {
        case .shell: nil
        case .hold: .holdKeystroke(control)
        case .shortcut: .keystroke(control, gesture)
        }
    }

    var shortcut: Keystroke? {
        guard kind != .shell, !text.split(separator: "+", omittingEmptySubsequences: false).contains(""),
              let key = try? Keystroke(parse: text),
              key.keyCode != Keystroke.fnKeyCode || !key.modifiers.contains(.function) else { return nil }
        return key
    }

    var action: Action? {
        if kind == .shell {
            return text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? nil : .shell(text)
        }
        guard let shortcut else { return nil }
        return kind == .hold ? .holdKeystroke(shortcut) : .keystroke(shortcut)
    }
}

extension ControlCenterModel {
    func edit(_ kind: ControlActionDraft.Kind, for control: DeviceControl, gesture: Gesture) {
        guard !busy, kind != .hold || (gesture == .tap && control.gestures.count > 1) else { return }
        stopRecording()
        actionDraft = ControlActionDraft(kind, control: control, gesture: gesture, current: actions[control]?[gesture])
    }

    func cancelEdit() {
        if let target = actionDraft?.target, recording == target { stopRecording() }
        actionDraft = nil
    }

    func saveAction() {
        guard let draft = actionDraft, let action = draft.action, recording == nil, !busy else { return }
        if setAction(action, for: draft.control, gesture: draft.gesture) {
            cancelEdit()
        } else {
            draft.error = configError
        }
    }
}
