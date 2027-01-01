import SwiftUI
import VibeKeyCore

struct DJIDeviceView: View {
    let model: ControlCenterModel
    let state: DJIMicWindowState
    let edit: () -> Void
    @State private var snapshot: DJIMicStatus?
    private var mic: DJIMicController { model.dji }
    private var bluetooth: Bool { mic.source == .mic2Bluetooth }

    var body: some View {
        GeometryReader { geometry in
            device(compact: geometry.size.height < 410)
        }
        .task(id: state.visible ? mic.source : nil) {
            guard state.visible else { return }
            while !Task.isCancelled {
                let latest = state.readStatus(mic.source)
                mic.refreshAccess()
                if snapshot != latest { snapshot = latest }
                try? await Task.sleep(for: .seconds(3))
            }
        }
    }

    private func device(compact: Bool) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: compact ? 8 : (snapshot?.headset == true ? 12 : 18)) {
                HStack(spacing: 6) {
                    if let image = mic.source.artwork(pressed: false) {
                        Image(nsImage: image).resizable().scaledToFit()
                            .frame(width: 124, height: compact ? 76 : 100)
                            .accessibilityHidden(true)
                    }
                    VStack(alignment: .leading, spacing: 7) {
                        Picker("Microphone", selection: Binding(get: { mic.source }, set: { source in
                            guard source != mic.source else { return }
                            model.stopRecording()
                            snapshot = nil
                            mic.select(source)
                        })) {
                            ForEach(DJIMicSource.allCases, id: \.self) { Text("DJI \($0.modelName)").tag($0) }
                        }
                        .labelsHidden()
                        .fixedSize()
                        .controlSize(.large)
                        if let snapshot {
                            connection(snapshot)
                        } else {
                            Text("Checking connection…").foregroundStyle(Color.djiDetail)
                        }
                    }
                    Spacer(minLength: 0)
                }
                if let snapshot {
                    if mic.paused, let message = mic.message {
                        DJIAudioRecoveryView(state: state, message: message)
                    } else if let message = mic.message {
                        DJINotice(message: message, pane: recoveryPane, state: state)
                    } else {
                        guidance(snapshot.linkStatus(for: mic))
                    }
                    Divider()
                    profile
                    Divider()
                    permissions(snapshot, compact: compact)
                }
            }
            .padding(.horizontal, 26)
            .padding(.top, 2)
            .padding(.bottom, compact ? 8 : 18)
        }
        .scrollBounceBehavior(.basedOnSize)
    }

    // Privacy actions already appear in the permissions rows.
    private var recoveryPane: SystemSettingsPane? {
        switch mic.recoveryPane {
        case .monitoring, .bluetoothPrivacy, .shortcutAccess: nil
        default: mic.recoveryPane
        }
    }

    private func connection(_ status: DJIMicStatus) -> some View {
        let link = status.linkStatus(for: mic)
        return HStack(spacing: 6) {
            switch link {
            case .verified:
                Image(systemName: "checkmark.circle.fill").foregroundStyle(.green)
            case .failed, .multiple, .audioInUse, .paused:
                Image(systemName: "exclamationmark.triangle").foregroundStyle(.primary)
            case .connecting:
                ProgressView().controlSize(.small)
            default:
                Image(systemName: bluetooth ? "antenna.radiowaves.left.and.right" : "cable.connector")
            }
            Text(link.title(bluetooth: bluetooth))
            if let battery = status.battery {
                Text("Battery \(battery)%").monospacedDigit()
            }
        }
        .foregroundStyle(Color.djiDetail)
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder
    private func guidance(_ link: DJIMicStatus.LinkStatus) -> some View {
        switch link {
        case .absent:
            if bluetooth {
                DJINotice(message: "Pair the transmitter with this Mac. Look for a steady blue light.",
                          pane: .bluetooth, state: state)
            } else {
                Text("Plug in the USB receiver and turn on its transmitter.")
            }
        case .multiple:
            Text("Connect only one \(mic.source.modelName) at a time.")
        case .audioInUse:
            DJIAudioRecoveryView(state: state, message: "Choose a different input, output and alert device.")
        case .detected:
            Text("Test the transmitter’s Link button before enabling shortcuts.")
        case .listening:
            Text("Press Link on the transmitter to test your shortcut.")
        case .verified: Text(verifiedHint)
        case .needsAccess: Text(accessHint)
        case .connecting, .failed, .paused:
            EmptyView()
        }
    }

    private var verifiedHint: String {
        if mic.enabled { return "Switch to your app. Editing or practicing pauses shortcuts." }
        if mic.needsShortcutAccess { return "Link works. Check permission to send shortcuts below." }
        if mic.canEnable { return "You can now enable shortcuts for this mic." }
        return "Complete a gesture with an assigned shortcut."
    }

    private var accessHint: String {
        if bluetooth && snapshot?.access == .unknown { return "Start a test to request Bluetooth access." }
        return "Allow \(bluetooth ? "Bluetooth" : "Input Monitoring") below to test the button."
    }

    private var profile: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Profile").font(.headline)
                Text(mic.profile.name).lineLimit(1)
                    .foregroundStyle(Color.djiDetail)
                    .help(mic.profile.name)
                Spacer(minLength: 4)
                Button("Edit Shortcuts…", action: edit).fixedSize()
            }
            HStack {
                Text(mic.profile.mode.title).fixedSize()
                Spacer()
                if mic.enabled && mic.gesture.expectsStop && mic.profile.mode == .timedSelector {
                    Text("Next press stops dictation").foregroundStyle(Color.djiDetail)
                    Button("Reset") { mic.cancelGestures() }
                        .help("Clear the last toggle without sending a shortcut")
                } else if mic.profile.mode == .timedSelector {
                    Text(mic.profile.actions.map(\.title).joined(separator: " → "))
                        .foregroundStyle(Color.djiDetail)
                } else if mic.profile.mode == .multiTap {
                    let assigned = mic.profile.actions.filter { !mic.profile[$0].isEmpty }
                    Text(assigned.map { mic.profile.title(for: $0) }.joined(separator: ", "))
                        .foregroundStyle(Color.djiDetail).multilineTextAlignment(.trailing)
                } else {
                    ShortcutKeycaps(text: mic.shortcut)
                }
            }
        }
    }

    private func permissions(_ status: DJIMicStatus, compact: Bool) -> some View {
        VStack(alignment: .leading, spacing: compact ? 8 : 12) {
            Text("Permissions").font(.headline)
            HStack {
                Text(bluetooth ? "Bluetooth" : "Input Monitoring")
                Spacer()
                if status.access == .allowed {
                    granted
                } else if status.access == .unknown && bluetooth {
                    Text("Ask on first test").foregroundStyle(Color.djiDetail)
                } else {
                    let pane: SystemSettingsPane = bluetooth ? .bluetoothPrivacy : .monitoring
                    Button(pane.title) { state.openSettings(pane) }
                }
            }
            HStack {
                Text("Send shortcuts")
                Spacer()
                if mic.shortcutAccess {
                    granted
                } else {
                    Button(SystemSettingsPane.shortcutAccess.title) { state.openSettings(.shortcutAccess) }
                        .accessibilityLabel("Open \(ShortcutAccess.paneName) for VibeKey")
                }
            }
            if !mic.shortcutAccess {
                VStack(alignment: .leading, spacing: 4) {
                    if mic.recoveryPane != .shortcutAccess { Text(ShortcutAccess.guidance) }
                    Text(ShortcutAccess.staleEntryHelp)
                }
                .fixedSize(horizontal: false, vertical: true)
                .font(.callout).foregroundStyle(Color.djiDetail)
            }
        }
    }

    private var granted: some View {
        Text("Allowed").foregroundStyle(Color.djiDetail)
    }
}

extension DJIMicStatus.LinkStatus {
    func title(bluetooth: Bool) -> String {
        switch self {
        case .needsAccess: "Permission needed"
        case .absent: bluetooth ? "Bluetooth disconnected" : "No USB receiver"
        case .multiple: "More than one mic"
        case .detected: bluetooth ? "Bluetooth connected" : "USB receiver connected"
        case .audioInUse: "Mac audio uses Mic 2"
        case .paused: "Link test paused"
        case .connecting: "Checking Link button"
        case .listening: "Waiting for a press"
        case .verified: "Link button verified"
        case .failed: "Link unavailable"
        }
    }
}

struct DJINotice: View {
    let message: String
    let pane: SystemSettingsPane?
    let state: DJIMicWindowState

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 16) {
                description.fixedSize(horizontal: true, vertical: false)
                settingsButton
            }
            VStack(alignment: .leading, spacing: 8) {
                description
                settingsButton
            }
        }
    }

    private var description: some View {
        Text(message).fixedSize(horizontal: false, vertical: true)
    }

    @ViewBuilder private var settingsButton: some View {
        if let pane { Button(pane.title) { state.openSettings(pane) } }
    }
}
