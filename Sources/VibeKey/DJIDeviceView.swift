import SwiftUI
import VibeKeyCore

struct DJIDeviceView: View {
    let model: ControlCenterModel
    let visible: Bool
    let edit: () -> Void
    @State private var status = DJIMicStatus()
    private var mic: DJIMicController { model.dji }
    private var bluetooth: Bool { mic.source == .mic2Bluetooth }

    var body: some View {
        Form {
            Section {
                Picker("Microphone", selection: Binding(get: { mic.source }, set: { source in
                    model.stopRecording()
                    mic.select(source)
                })) {
                    ForEach(DJIMicSource.allCases, id: \.self) { Text("DJI \($0.modelName)").tag($0) }
                }
                LabeledContent {
                    if let battery = status.battery {
                        Label("\(battery)%", systemImage: "battery.50percent").foregroundStyle(.secondary)
                    }
                    Label {
                        Text(connection)
                    } icon: {
                        Image(systemName: icon).foregroundStyle(connected ? Color.green : Color.secondary)
                    }
                    if bluetooth && status.devices == 0 {
                        Button("Connect…") { DJISystemPane.bluetooth.open() }
                    }
                } label: {
                    Text(bluetooth ? "Bluetooth" : "USB receiver")
                }
                if bluetooth && status.headset {
                    HStack {
                        Label("Choose a different sound input and output to keep Link working.",
                              systemImage: "exclamationmark.triangle")
                            .fixedSize(horizontal: false, vertical: true)
                        Spacer()
                        Button("Sound…") { DJISystemPane.sound.open() }
                    }
                }
            } footer: {
                if !status.headset { FooterText(setup).font(.callout).foregroundStyle(.secondary) }
            }

            Section {
                LabeledContent(bluetooth ? "Bluetooth access" : "Input Monitoring") {
                    switch status.access {
                    case .allowed: granted
                    case .unknown:
                        if bluetooth {
                            Text("Requested on first test").foregroundStyle(.secondary)
                        } else {
                            Button("Allow…") { DJISystemPane.monitoring.open() }
                        }
                    case .denied:
                        Button("Open Settings…") {
                            (bluetooth ? DJISystemPane.bluetoothPrivacy : .monitoring).open()
                        }
                    }
                }
                LabeledContent("Accessibility") {
                    if status.accessibility {
                        granted
                    } else {
                        Button("Allow…") {
                            if !AXIsProcessTrustedWithOptions(["AXTrustedCheckOptionPrompt": true] as CFDictionary) {
                                DJISystemPane.accessibility.open()
                            }
                        }
                    }
                }
            } header: {
                Text("Permissions")
            } footer: {
                if !status.accessibility { FooterText("Accessibility is only needed to send shortcuts.") }
            }

            Section {
                LabeledContent("Profile") {
                    Text(mic.profile.name).lineLimit(1)
                    Button("Edit…", action: edit)
                }
                LabeledContent("Button mode", value: mic.profile.mode.title)
                if mic.enabled && mic.gesture.expectsStop && mic.profile.mode == .timedSelector {
                    LabeledContent("Next press stops dictation") {
                        Button("Reset") { mic.cancelGestures() }
                            .help("Forget the last toggle without sending a shortcut")
                    }
                } else {
                    LabeledContent("Dictation shortcut") { DJIKeycaps(text: mic.shortcut) }
                }
            } footer: {
                FooterText(nextStep).font(.callout).foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
        .task(id: visible ? mic.source : nil) {
            guard visible else { return }
            while !Task.isCancelled {
                let snapshot = DJIMicStatus.read(mic.source)
                if snapshot != status { status = snapshot }
                try? await Task.sleep(for: .seconds(3))
            }
        }
    }

    private var granted: some View {
        Label("Allowed", systemImage: "checkmark.circle.fill").foregroundStyle(.secondary)
    }

    private var connected: Bool { mic.ready || status.devices == 1 }

    private var connection: String {
        if mic.ready { return "Link ready" }
        if mic.listening { return "Connecting…" }
        switch status.devices {
        case 1: return "Connected"
        case 0: return "Disconnected"
        case nil: return "Access needed"
        default: return "Multiple devices"
        }
    }

    private var icon: String {
        if connected { return "checkmark.circle.fill" }
        return (status.devices ?? 0) > 1 ? "exclamationmark.triangle" : "circle.dashed"
    }

    private var setup: String {
        if (status.devices ?? 0) > 1 { return "Connect just one \(mic.source.modelName) to test its button." }
        if bluetooth {
            return connected
                ? "Use another sound input and output so Mic 2 can send button presses."
                : "Pair the transmitter in Bluetooth settings. A solid blue light means it’s connected."
        }
        return connected ? "Test the Link button on the transmitter paired with this receiver."
            : "Plug in the receiver and turn on the transmitter. The charging cable alone won’t work."
    }

    private var nextStep: String {
        if mic.enabled { return "Switch to your dictation app. Opening Shortcuts or Practice pauses delivery." }
        if mic.canEnable { return "Link verified. Enable shortcuts to use this profile in other apps." }
        if mic.ready { return "Press Link on the transmitter. See the result in Practice." }
        return "Use Test Link Button for the transmitter or try the picture in Practice."
    }
}
