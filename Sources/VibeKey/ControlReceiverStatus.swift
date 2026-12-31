import SwiftUI
import VibeKeyCore

struct ControlReceiverStatus: View {
    let model: ControlCenterModel

    var body: some View {
        HStack {
            if !model.inputAvailable {
                Label("Input Monitoring required", systemImage: "keyboard")
            } else if model.connected {
                Label("Receiver connected", systemImage: "cable.connector")
                Spacer()
                if let battery = model.battery {
                    Label(battery.text, systemImage: battery.symbolName)
                        .accessibilityLabel("Battery \(battery.text)")
                } else if let read = model.readBattery {
                    BatteryRetry(read: read)
                }
            } else {
                Label("Receiver disconnected", systemImage: "cable.connector")
            }
        }
        .foregroundStyle(Color.editorDetail)
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// The receiver can be present while the pad sleeps. Only a click makes a request here.
private struct BatteryRetry: View {
    let read: () -> Bool
    @State private var waiting = false
    @State private var tried = false
    @State private var requested = false

    var body: some View {
        HStack(spacing: 6) {
            if tried && !waiting { Text("Wake the pad.").font(.callout) }
            Button(label) {
                tried = true
                requested = read()
                waiting = true
            }
            .disabled(waiting)
            .controlSize(.small)
            .help("Wake the pad with its power switch, then check the battery.")
            .accessibilityLabel(waiting ? label : "Check pad battery")
        }
        .task(id: waiting) {
            guard waiting else { return }
            try? await Task.sleep(for: .seconds(BatteryMonitor.retryInterval))
            if !Task.isCancelled { waiting = false }
        }
    }

    private var label: String {
        if waiting { return requested ? "Checking…" : "Try again shortly" }
        return tried ? "Retry" : "Check Battery"
    }
}
