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
        if case .djiShortcut = model.recording { model.stopRecording() }
    }

    func windowWillClose(_ notification: Notification) {
        if !model.dji.enabled { model.dji.stop() }
    }
}

struct DJIMicView: View {
    let model: ControlCenterModel
    private var mic: DJIMicController { model.dji }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 0) {
                transmitter.frame(width: 382)
                Divider()
                inspector
            }
            Divider()
            controls.padding(16)
        }
        .frame(width: 880, height: 560)
    }

    private var transmitter: some View {
        VStack(spacing: 0) {
            Picker("Microphone", selection: Binding(get: { mic.source }, set: { source in
                model.stopRecording()
                mic.select(source)
            })) {
                ForEach(DJIMicSource.allCases, id: \.self) { Text($0.modelName).tag($0) }
            }
            .labelsHidden()
            .pickerStyle(.segmented)
            .padding(.horizontal, 28)
            .padding(.top, 28)
            Spacer()
            DJIMicArtwork(model: model)
            Spacer()
            Text("DJI \(mic.source.modelName)").font(.title2.weight(.semibold))
            Label(mic.source == .mic2Bluetooth ? "Bluetooth transmitter" : "USB receiver",
                  systemImage: mic.source == .mic2Bluetooth ? "antenna.radiowaves.left.and.right" : "cable.connector")
                .foregroundStyle(.secondary)
                .padding(.top, 5)
                .padding(.bottom, 30)
        }
    }

    private var inspector: some View {
        Form {
            Section {
                DJIMicProfilePicker(model: model)
            } footer: {
                FooterText(mic.listening ? "Changing the profile or microphone stops listening."
                           : "Each microphone remembers its own profiles on this Mac.")
            }

            Section {
                ForEach(DJITapGesture.allCases, id: \.self) { gesture in
                    DJIMicShortcutRow(model: model, gesture: gesture)
                }
            } header: {
                Text("Link button")
            } footer: {
                FooterText(mic.listening ? "Stop listening to edit shortcuts."
                           : "Click to record a shortcut. Use Type… if another app captures it.")
            }

            Section {
                VStack(alignment: .leading, spacing: 6) {
                    Label(feedback, systemImage: feedbackIcon).font(.headline)
                    Text(instructions)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(.vertical, 4)
            }
        }
        .formStyle(.grouped)
    }

    private var controls: some View {
        HStack {
            Label {
                Text(mic.enabled ? "Shortcuts enabled" : mic.listening ? "Test mode" : "Listening off")
            } icon: {
                Circle()
                    .fill(mic.enabled ? Color.green : mic.listening ? Color.accentColor : Color.secondary)
                    .frame(width: 8, height: 8)
            }
            if mic.listening {
                Text(mic.enabled ? "Sent \(mic.sentCount)" : "Test taps \(mic.testCount)")
                    .monospacedDigit().foregroundStyle(.secondary)
            }
            Spacer()
            if mic.listening { Button("Stop Listening") { mic.stop() } }
            if !mic.enabled {
                Button(mic.listening ? "Enable Shortcuts" : "Start Test") {
                    if mic.listening { mic.enable() } else { mic.startTesting() }
                }
                .buttonStyle(.borderedProminent)
                .disabled(model.recording != nil || (mic.listening && !mic.canEnable))
            }
        }
    }

    private var feedbackIcon: String {
        if !mic.listening && mic.message != nil { return "exclamationmark.triangle" }
        return mic.enabled || mic.canEnable ? "checkmark.circle" : "hand.tap"
    }

    private var feedback: String {
        if !mic.listening { return mic.message == nil ? "Test your Link button" : "Check your setup" }
        if mic.pendingTaps > 0 { return mic.pendingTaps == 1 ? "One tap…" : "Two taps…" }
        if let gesture = mic.lastGesture {
            let text = mic.profile[gesture]
            return "\(gesture.title)  →  \(text.isEmpty ? "No action" : KeyLabel.symbols(text))"
        }
        return mic.enabled ? "Listening for Link" : "Test your Link button"
    }

    private var instructions: String {
        if let message = mic.message { return message }
        if mic.enabled { return "You can close this window. Choose Stop DJI Mic in the menu to stop listening." }
        if mic.pendingTaps > 0 { return "Tap again within 0.8 seconds or wait to finish. Test taps send no keys." }
        if mic.canEnable { return "Test taps send no keys. Enable shortcuts when you’re ready." }
        if mic.listening {
            return mic.profile.hasMultipleTaps
                ? "Tap Link about half a second apart to try each gesture. Test taps send no keys."
                : "Tap the transmitter’s Link button once. Test taps send no keys."
        }
        return mic.source == .mic2Bluetooth
            ? "Connect Mic 2 in Bluetooth settings. Choose another sound input and output before testing."
            : "Plug in the receiver, turn on the transmitter and start a test. Test taps send no keys."
    }
}
