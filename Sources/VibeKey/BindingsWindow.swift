import AppKit
import SwiftUI
import VibeKeyCore

@MainActor
final class BindingsModel: ObservableObject {
    struct Row: Identifiable {
        let control: DeviceControl
        var keys: String
        var status = ""
        var busy = false
        var id: Int { control.rawValue }
    }

    /// Keys that type nothing on their own, so only VibeKey reacts; the mic keeps a dictation chord.
    static let suggested: [DeviceControl: String] = [
        .mic: "ctrl+option+space", .check: "f16", .cancel: "f17",
        .dialClick: "f18", .dialRight: "f19", .dialLeft: "f20",
    ]

    @Published var rows = DeviceControl.allCases.map { Row(control: $0, keys: BindingsModel.suggested[$0] ?? "") }
    @Published var recording: DeviceControl?
    @Published var updateConfig = true

    private var monitor: Any?
    private let onConfigChanged: () -> Void

    init(onConfigChanged: @escaping () -> Void) {
        self.onConfigChanged = onConfigChanged
    }

    func record(_ control: DeviceControl) {
        stopRecording()
        recording = control
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            MainActor.assumeIsolated { self?.captured(event) }
            return nil
        }
    }

    func stopRecording() {
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
        recording = nil
    }

    private func captured(_ event: NSEvent) {
        guard let control = recording, let index = rows.firstIndex(where: { $0.control == control }) else { return }
        var modifiers = ModifierSet()
        let flags = event.modifierFlags
        if flags.contains(.control) { modifiers.insert(.control) }
        if flags.contains(.option) { modifiers.insert(.option) }
        if flags.contains(.shift) { modifiers.insert(.shift) }
        if flags.contains(.command) { modifiers.insert(.command) }
        if let name = Keystroke.describe(keyCode: event.keyCode, modifiers: modifiers) {
            rows[index].keys = name
            rows[index].status = ""
        } else {
            rows[index].status = "That key can't be bound — type its name instead"
        }
        stopRecording()
    }

    func write(_ control: DeviceControl) {
        guard let index = rows.firstIndex(where: { $0.control == control }) else { return }
        let keys = rows[index].keys
        let binding: DeviceBinding
        do {
            binding = try DeviceBinding(parse: keys)
        } catch {
            rows[index].status = "\(error)"
            return
        }
        rows[index].busy = true
        rows[index].status = "Writing…"
        let updateConfig = updateConfig
        // DeviceWriter waits on its own thread's run loop for the device's acknowledgements.
        Thread { [weak self] in
            let outcome: String
            do {
                _ = try DeviceWriter().bind(control, to: binding)
                outcome = "✓ Device now types \(keys)" + (updateConfig ? Self.syncConfig(control, binding) : "")
            } catch {
                outcome = "✗ \(error)"
            }
            DispatchQueue.main.async {
                MainActor.assumeIsolated {
                    guard let self, let row = self.rows.firstIndex(where: { $0.control == control }) else { return }
                    self.rows[row].busy = false
                    self.rows[row].status = outcome
                    if outcome.contains("config updated") { self.onConfigChanged() }
                }
            }
        }.start()
    }

    private nonisolated static func syncConfig(_ control: DeviceControl, _ binding: DeviceBinding) -> String {
        do {
            let current = try Data(contentsOf: configURL)
            switch try ConfigEditor.update(json: current, control: control.configName, binding: binding) {
            case let .updated(data):
                let backup = configURL.appendingPathExtension("bak")
                try? FileManager.default.removeItem(at: backup)
                try FileManager.default.copyItem(at: configURL, to: backup)
                try data.write(to: configURL, options: .atomic)
                return "; config updated (backup: config.json.bak)"
            case .unchanged:
                return "; config already matches"
            case .noSuchControl:
                return "; no \"\(control.configName)\" control in config.json"
            }
        } catch {
            return "; config not updated: \(error)"
        }
    }
}

struct BindingsView: View {
    @ObservedObject var model: BindingsModel

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Choose what each control types. Writes go to the device immediately.")
                .foregroundStyle(.secondary)
            Grid(alignment: .leading, horizontalSpacing: 10, verticalSpacing: 8) {
                ForEach($model.rows) { $row in
                    GridRow {
                        Text(row.control.title).frame(width: 80, alignment: .leading)
                        TextField("keys, e.g. f16", text: $row.keys).frame(width: 170)
                        Button(model.recording == row.control ? "Press a key…" : "Record") {
                            model.recording == row.control ? model.stopRecording() : model.record(row.control)
                        }
                        .fixedSize()
                        .frame(width: 100, alignment: .leading)
                        Button("Write") { model.write(row.control) }
                            .fixedSize()
                            .disabled(row.busy || row.keys.isEmpty)
                        Text(row.status)
                            .font(.caption)
                            .foregroundStyle(row.status.hasPrefix("✗") ? .red : .secondary)
                            .frame(width: 280, alignment: .leading)
                            .lineLimit(2)
                    }
                }
            }
            Toggle("Update config.json to match", isOn: $model.updateConfig)
            Text("Quit Ulanzi Studio first. Keys that type nothing on their own (F13–F20) keep other apps unaffected.")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .padding(16)
    }
}

@MainActor
final class BindingsWindowController {
    private var window: NSWindow?
    private let model: BindingsModel

    init(onConfigChanged: @escaping () -> Void) {
        model = BindingsModel(onConfigChanged: onConfigChanged)
    }

    func show() {
        if window == nil {
            let window = NSWindow(contentViewController: NSHostingController(rootView: BindingsView(model: model)))
            window.title = "VibeKey — Bind Keys"
            window.styleMask = [.titled, .closable]
            window.isReleasedWhenClosed = false
            self.window = window
        }
        window?.center()
        NSApp.activate()
        window?.makeKeyAndOrderFront(nil)
    }
}
