import AppKit
import Testing
@testable import VibeKey
import VibeKeyCore

@MainActor
struct ControlEditorTests {
    private func withEditor(_ check: (ControlCenterModel, URL) throws -> Void) throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: false)
        defer { try? FileManager.default.removeItem(at: directory) }
        let file = directory.appendingPathComponent("config.json")
        let empty = Data(#"{"schema_version":1,"controls":[]}"#.utf8)
        try ConfigEditor.apply(Presets.both, to: empty).write(to: file)
        try check(ControlCenterModel(config: file, onConfigChanged: {}), file)
    }

    @Test func switchingControlsCancelsOnlyThePadRecorder() {
        let model = AppFeatureTests.Recorder().model
        model.recording = .binding(.check)
        model.liveModifiers = .control
        model.selected = .cancel
        #expect(model.recording == nil)
        #expect(model.liveModifiers.isEmpty)
        model.recording = .djiShortcut(.single)
        model.selected = .check
        #expect(model.recording == .djiShortcut(.single))
    }

    @Test func shellCommandsRequireAnExplicitSave() throws {
        try withEditor { model, file in
            let initial = try Data(contentsOf: file)
            model.edit(.shell, for: .check, gesture: .tap)
            let draft = try #require(model.actionDraft)
            #expect(draft.text.isEmpty)
            draft.text = " \t "
            model.saveAction()
            #expect(model.actionDraft != nil)
            draft.text = "echo example"
            model.cancelEdit()
            #expect(try Data(contentsOf: file) == initial)
            model.edit(.shell, for: .check, gesture: .tap)
            model.actionDraft?.text = "echo saved"
            model.saveAction()
            #expect(model.actionDraft == nil)
            #expect(model.actions[.check]?[.tap] == .shell("echo saved"))
            #expect(try Data(contentsOf: file.appendingPathExtension("bak")) == initial)
            model.edit(.shell, for: .check, gesture: .tap)
            #expect(model.actionDraft?.text == "echo saved")
        }
    }

    @Test func holdingFnReplacesOtherGesturesOnlyOnSave() throws {
        try withEditor { model, file in
            let initial = try Data(contentsOf: file)
            model.edit(.hold, for: .check, gesture: .tap)
            let draft = try #require(model.actionDraft)
            #expect(draft.target == .holdKeystroke(.check))
            model.recording = draft.target
            _ = model.recorded(isFlags: true, keyCode: 0x3F, flags: .function)
            _ = model.recorded(isFlags: true, keyCode: 0x3F, flags: [])
            #expect(draft.text == "fn")
            #expect(model.recording == nil)
            #expect(model.gestures(for: .check) == [.tap, .doubleTap, .hold])
            #expect(try Data(contentsOf: file) == initial)
            model.saveAction()
            let held = try Keystroke(parse: "fn")
            #expect(model.actions[.check] == [.tap: .holdKeystroke(held)])
            #expect(model.gestures(for: .check) == [.tap])
            model.edit(.hold, for: .check, gesture: .tap)
            #expect(model.actionDraft?.text == "fn")
        }
    }

    @Test func shortcutPreviewKeepsTheChosenControlAndGesture() throws {
        try withEditor { model, file in
            let initial = try Data(contentsOf: file)
            model.edit(.shortcut, for: .check, gesture: .doubleTap)
            let draft = try #require(model.actionDraft)
            #expect(draft.target == .keystroke(.check, .doubleTap))
            model.recording = draft.target
            _ = model.recorded(isFlags: false, keyCode: 0x00, flags: [.command, .function])
            #expect(draft.text == "fn+cmd+a")
            #expect(try Data(contentsOf: file) == initial)
            model.recording = draft.target
            _ = model.recorded(isFlags: false, keyCode: 53, flags: [])
            #expect(model.recording == nil)
            #expect(draft.text == "fn+cmd+a")
            model.saveAction()
            let key = try Keystroke(parse: "fn+cmd+a")
            #expect(model.actions[.check]?[.doubleTap] == .keystroke(key))
            #expect(model.actions[.check]?[.tap] == Presets.both.actions[.check]?[.tap])
        }
    }

    @Test func failedSaveKeepsTheDraftOpenForCorrection() throws {
        try withEditor { model, file in
            model.edit(.shell, for: .check, gesture: .hold)
            let draft = try #require(model.actionDraft)
            draft.text = "echo retry"
            try Data("broken".utf8).write(to: file)
            model.saveAction()
            #expect(model.actionDraft?.text == "echo retry")
            #expect(draft.error != nil)
            #expect(try Data(contentsOf: file) == Data("broken".utf8))
        }
    }

    @Test func deviceWritesRequireAnIdleConnectedPad() {
        let model = AppFeatureTests.Recorder().model
        model.ulanziRunning = false
        #expect(!model.canWrite)
        model.connected = true
        #expect(model.canWrite)
        model.recording = .binding(.mic)
        #expect(!model.canWrite)
        model.stopRecording()
        model.installingPreset = true
        #expect(!model.canWrite)
        model.installingPreset = false
        model.writeStates[.cancel] = .writing
        #expect(!model.canWrite)
        model.writeStates[.cancel] = .idle
        model.ulanziRunning = true
        #expect(!model.canWrite)
    }

    @Test func aPadOnlyWriteSurvivesReloadWithoutChangingMacActions() throws {
        try withEditor { model, file in
            let original = try Data(contentsOf: file)
            model.connected = true
            model.syncConfig = false
            model.drafts[.mic] = "f15"
            let key = try DeviceBinding(parse: "f15")
            model.finishWrite(.mic, binding: key, text: "f15", result: .success(()))
            model.loadConfig()
            #expect(model.draft(for: .mic) == "f15")
            #expect(model.bindings[.mic]?.text == "ctrl+option+space")
            #expect(try Data(contentsOf: file) == original)
            #expect(model.control(forUsage: key.usage, modifiers: []) == .mic)
            model.connected = false
            #expect(model.draft(for: .mic) == "ctrl+option+space")
        }
    }

    @Test func statusKeepsPauseVisibleWhenThereIsNoBatteryReading() {
        let model = AppFeatureTests.Recorder().model
        model.connected = true
        model.actionsPaused = true
        #expect(model.statusText == "Receiver connected · Actions paused")
        model.battery = BatteryStatus(percent: 80, charging: false)
        #expect(model.statusText == "Receiver connected · Battery 80% · Actions paused")
        model.connected = false
        #expect(model.statusText == "Receiver disconnected · Actions paused")
        model.inputAvailable = false
        #expect(model.statusText.contains("Input Monitoring"))
        #expect(!model.canWrite)
    }

    @Test func invalidTypedShortcutsAndHeldDialStepsCannotBeSaved() throws {
        try withEditor { model, file in
            let original = try Data(contentsOf: file)
            model.edit(.hold, for: .dialRight, gesture: .tap)
            #expect(model.actionDraft == nil)
            model.edit(.shortcut, for: .dialRight, gesture: .tap)
            let draft = try #require(model.actionDraft)
            #expect(draft.text == "down")
            for invalid in ["", "ctrl+", "fn+fn", "option++d", "fn+notakey"] {
                draft.text = invalid
                #expect(draft.action == nil)
                model.saveAction()
            }
            #expect(try Data(contentsOf: file) == original)
        }
    }

    @Test func syncToMacRepairsAFailedConfigUpdateWithoutTouchingOtherGestures() throws {
        try withEditor { model, file in
            let original = try Data(contentsOf: file)
            let key = try DeviceBinding(parse: "f15")
            model.connected = true
            try Data("broken".utf8).write(to: file)
            model.finishWrite(.check, binding: key, text: "f15", result: .success(()))
            guard case .failed = model.writeStates[.check] else {
                Issue.record("a partial update needs a warning")
                return
            }
            #expect(model.padOverrides[.check] == key)
            #expect(model.bindings[.check]?.text == "f16")
            try original.write(to: file)
            model.syncToMac(.check)
            #expect(model.padOverrides.isEmpty)
            #expect(model.bindings[.check] == key)
            #expect(model.actions[.check] == Presets.both.actions[.check])
            #expect(model.preset == nil)
        }
    }

    @Test func controlPressDuringAnEditDoesNotRetargetTheDraft() throws {
        try withEditor { model, _ in
            model.edit(.shortcut, for: .check, gesture: .hold)
            let draft = try #require(model.actionDraft)
            draft.text = "cmd+d"
            let usage = try #require(model.bindings[.cancel]?.usage)
            model.handle(KeyEvent(usage: usage, modifiers: [], phase: .down))
            #expect(model.selected == .check)
            #expect(model.pressed == [.cancel])
            model.handle(KeyEvent(usage: usage, modifiers: [], phase: .up))
            model.saveAction()
            #expect(model.pressed.isEmpty)
            #expect(model.actions[.check]?[.hold] == draft.action)
            #expect(model.actions[.cancel] == Presets.both.actions[.cancel])
        }
    }

    @Test func theSameKeyLegendFitsLongChordsInBothEditors() {
        #expect(ShortcutKeycaps.compact("fn+ctrl+option+shift+cmd+forwarddelete") == "fn⌃⌥⇧⌘ ⌦")
        #expect(ShortcutKeycaps.compact("ctrl+option+space") == "⌃⌥ Space")
        #expect(ShortcutKeycaps.compact("f15") == "F15")
    }
}
