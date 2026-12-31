import SwiftUI
import VibeKeyCore

@MainActor
final class DJIMicWindowController: NSObject, NSWindowDelegate {
    private let model: ControlCenterModel
    private let window: NSWindow

    init(model: ControlCenterModel) {
        self.model = model
        window = NSWindow(contentViewController: NSHostingController(rootView: DJIMicView(model: model)))
        super.init()
        window.title = "DJI Mic"
        window.styleMask = [.titled, .closable, .miniaturizable]
        window.isReleasedWhenClosed = false
        window.delegate = self
        window.center()
    }

    func show() {
        model.stopRecording()
        NSApp.activate()
        window.makeKeyAndOrderFront(nil)
    }

    func windowDidResignKey(_ notification: Notification) {
        if model.recording == .djiShortcut { model.stopRecording() }
    }

    func windowWillClose(_ notification: Notification) {
        if !model.dji.enabled { model.dji.stop() }
    }
}

struct DJIMicView: View {
    let model: ControlCenterModel
    private var mic: DJIMicController { model.dji }
    @State private var typing = false
    @State private var draft = ""

    var body: some View {
        VStack(spacing: 0) {
            Form {
                Section {
                    Picker("Microphone", selection: Binding(get: { mic.source }, set: { source in
                        model.stopRecording()
                        mic.select(source)
                    })) {
                        ForEach(DJIMicSource.allCases, id: \.self) { Text($0.title).tag($0) }
                    }
                    LabeledContent("Dictation shortcut") {
                        KeyRecorder(model: model, target: .djiShortcut, text: mic.shortcut)
                        Button("Type…") {
                            model.stopRecording()
                            draft = mic.shortcut
                            typing = true
                        }
                        .popover(isPresented: $typing, arrowEdge: .leading) { shortcutEditor }
                    }
                    .disabled(mic.listening)
                } footer: {
                    Text(mic.listening
                         ? "Stop listening to change the shortcut. Switching microphones stops listening."
                         : "Click to record your dictation toggle, or type it if another app captures the keys.")
                }
                Section {
                    HStack {
                        Label(status, systemImage: mic.enabled ? "checkmark.circle.fill" : "mic")
                            .foregroundStyle(mic.enabled ? Color.green : Color.primary)
                        Spacer()
                        if mic.listening {
                            Text(mic.enabled ? "Sent \(mic.sentCount)" : "Test taps \(mic.testCount)")
                                .monospacedDigit()
                                .foregroundStyle(.secondary)
                        }
                    }
                    Text(instructions)
                        .fixedSize(horizontal: false, vertical: true)
                } footer: {
                    if mic.source == .mic2Bluetooth {
                        Text("Bluetooth carries audio too. VibeKey skips it and keeps only button events.")
                    } else {
                        Text("Only VibeKey receives button taps while listening. USB audio stays available.")
                    }
                }
            }
            .formStyle(.grouped)
            Divider()
            HStack {
                if mic.listening { Button("Stop Listening") { mic.stop() } }
                Spacer()
                if !mic.enabled {
                    Button(mic.listening ? "Enable Shortcut" : "Start Test") {
                        if mic.listening { mic.enable() } else { mic.startTesting() }
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(model.recording != nil || (mic.listening && mic.testCount == 0))
                }
            }
            .padding(16)
        }
        .frame(width: 480, height: 380)
    }

    private var shortcutEditor: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Dictation shortcut").font(.headline)
            TextField("ctrl+option+space", text: $draft)
                .textFieldStyle(.roundedBorder)
                .accessibilityLabel("Shortcut name")
            Text("Type a combination like ctrl+option+d or a function key like f18.")
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            HStack {
                Button("Reset") { draft = DJIMicController.defaultShortcut }
                Spacer()
                Button("Cancel") { typing = false }.keyboardShortcut(.cancelAction)
                Button("Save") {
                    mic.setShortcut(draft)
                    typing = false
                }
                .keyboardShortcut(.defaultAction)
                .disabled(!canSave)
            }
        }
        .frame(width: 300)
        .multilineTextAlignment(.leading)
        .padding()
    }

    private var canSave: Bool {
        guard let shortcut = DJIMicController.normalizedShortcut(draft) else { return false }
        return shortcut != mic.shortcut
    }

    private var status: String {
        if mic.enabled { return "Shortcut enabled" }
        return mic.listening ? "Test mode" : "Listening off"
    }

    private var instructions: String {
        if let message = mic.message { return message }
        if mic.enabled {
            return "Tap Link to send \(KeyLabel.symbols(mic.shortcut)). You can close this window."
        }
        if mic.listening {
            return mic.testCount == 0
                ? "Tap the transmitter’s Link button once. Test taps send no keys."
                : "Link detected. Enable the shortcut when you’re ready."
        }
        return mic.source == .mic2Bluetooth
            ? "Connect the Mic 2 in Bluetooth settings, then start a test."
            : "Plug the receiver into your Mac and turn on the transmitter, then start a test."
    }
}
