import SwiftUI
import VibeKeyCore

struct DJIMicShortcuts: View {
    let model: ControlCenterModel
    private var mic: DJIMicController { model.dji }
    private var profile: DJIMicProfile { mic.profile }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                DJIMicProfilePicker(model: model)
                VStack(alignment: .leading, spacing: 9) {
                    Picker("Button mode", selection: Binding(get: { profile.mode }, set: { mode in
                        model.stopRecording()
                        mic.editProfiles { $0.setMode(mode) }
                    })) {
                        ForEach(DJIMicMode.allCases, id: \.self) { Text($0.title).tag($0) }
                    }
                    .labelsHidden()
                    .pickerStyle(.segmented)
                    detail(explanation)
                }

                VStack(alignment: .leading, spacing: 0) {
                    if profile.mode != .dictationOnly {
                        Text("Link button").font(.headline).padding(.bottom, 4)
                    }
                    ForEach(profile.actions, id: \.self) { action in
                        if action != profile.actions.first { Divider() }
                        DJIMicShortcutRow(model: model, gesture: action)
                    }
                    if let message = mic.message, !mic.linkFailed, mic.recoveryPane == nil,
                       mic.ready || !mic.listening {
                        Label(message, systemImage: "exclamationmark.triangle")
                            .fixedSize(horizontal: false, vertical: true)
                    } else if model.recording == nil && profile.mode != .dictationOnly {
                        detail("Select an action to record keys. Open its menu to type a shortcut.")
                    }
                }
                if profile.mode == .timedSelector {
                    Divider()
                    timing
                } else if profile.mode == .multiTap {
                    multiTap
                }
            }
            .padding(.horizontal, 26)
            .padding(.top, 6)
            .padding(.bottom, 20)
        }
        .scrollBounceBehavior(.basedOnSize)
    }

    private func detail(_ text: String) -> some View {
        Text(text).font(.callout).foregroundStyle(Color.djiDetail)
            .fixedSize(horizontal: false, vertical: true)
    }

    private var explanation: String {
        switch profile.mode {
        case .dictationOnly:
            "Press Link once to start dictation and again to stop."
        case .multiTap:
            profile.hasMultipleTaps
                ? "Tap about half a second apart. VibeKey waits 0.8 seconds for another tap."
                : "Only single tap has a shortcut. Add the others below."
        case .timedSelector:
            "Press Link to start, then again to choose. " +
                "Send presses \(KeyLabel.symbols(profile[.send])) in the active app."
        }
    }

    @ViewBuilder private var multiTap: some View {
        if !profile.hasMultipleTaps {
            Button("Assign Undo and Redo") {
                model.stopRecording()
                mic.editProfiles {
                    $0.set("cmd+z", for: .double)
                    $0.set("shift+cmd+z", for: .triple)
                }
            }
            .help("Double tap to undo and triple tap to redo")
        }
        if mic.source == .miniUSB {
            detail("Rapid taps can switch the Mic Mini’s connection mode. Use Timed Selector if that happens.")
        }
    }

    private var timing: some View {
        VStack(spacing: 10) {
            HStack {
                Text("Beat order")
                Spacer()
                Picker("Beat order", selection: setting(\.order)) {
                    ForEach(DJIBeatOrder.allCases, id: \.self) { order in
                        Text(order.actions.map(\.title).joined(separator: " → ")).tag(order)
                    }
                }
                .labelsHidden().fixedSize()
            }
            HStack {
                Text("Beat length")
                Spacer()
                Picker("Beat length", selection: setting(\.pace)) {
                    ForEach(DJISelectorPace.allCases, id: \.self) { pace in
                        Text("\(String(describing: pace).capitalized) · \(pace.rawValue) ms").tag(pace)
                    }
                }
                .labelsHidden().fixedSize()
            }
            HStack {
                Text("Highlight")
                Spacer()
                Circle().fill(profile.selector.tint.color).frame(width: 12, height: 12)
                    .accessibilityHidden(true)
                Picker("Highlight color", selection: setting(\.tint)) {
                    ForEach(DJISelectorTint.allCases, id: \.self) { tint in
                        Text(tint == .system ? "System accent" : tint.rawValue.capitalized).tag(tint)
                    }
                }
                .labelsHidden().fixedSize()
            }
        }
    }

    private func setting<Value>(_ key: WritableKeyPath<DJISelectorSettings, Value>) -> Binding<Value> {
        Binding(get: { profile.selector[keyPath: key] }, set: { value in
            model.stopRecording()
            mic.editProfiles { $0.configureSelector { $0[keyPath: key] = value } }
        })
    }
}

struct DJIMicProfilePicker: View {
    let model: ControlCenterModel
    private var mic: DJIMicController { model.dji }
    @State private var naming = false
    @State private var duplicating = false
    @State private var deleting = false
    @State private var name = ""

    var body: some View {
        HStack(spacing: 8) {
            Text("\(mic.source.modelName) profile").font(.headline).fixedSize()
            Spacer(minLength: 0)
            Picker("Profile", selection: Binding(get: { mic.profile.name }, set: { choice in
                model.stopRecording()
                mic.editProfiles { $0.select(choice) }
            })) {
                ForEach(mic.profiles.items, id: \.name) { profile in
                    Text(profile.name).tag(profile.name)
                }
            }
            .labelsHidden().lineLimit(1)
            .frame(maxWidth: 230)
            .help(mic.profile.name)
            Menu {
                Button("Duplicate Profile…") { editName(duplicate: true) }
                Button("Rename Profile…") { editName(duplicate: false) }
                Divider()
                Button("Delete Profile…", role: .destructive) {
                    model.stopRecording()
                    deleting = true
                }
                .disabled(mic.profiles.items.count == 1)
            } label: {
                Image(systemName: "ellipsis.circle")
                    .accessibilityLabel("Manage profiles")
                    .frame(width: 24, height: 24)
            }
            .menuStyle(.borderlessButton)
            .menuIndicator(.hidden)
            .fixedSize()
            .accessibilityLabel("Manage profiles")
            .help("Duplicate, rename or delete this profile")
            .disabled(mic.enabled)
        }
        .alert(duplicating ? "Duplicate Profile" : "Rename Profile", isPresented: $naming) {
            TextField("Profile name", text: $name)
            Button("Cancel", role: .cancel) {}
            Button(duplicating ? "Duplicate" : "Rename") {
                mic.editProfiles {
                    if duplicating { $0.duplicate(as: name) } else { $0.rename(to: name) }
                }
            }
            .disabled(!mic.profiles.canUseName(name))
        } message: {
            Text("Choose a unique name for this \(mic.source.modelName) profile, up to 40 characters.")
        }
        .alert("Delete “\(mic.profile.name)”?", isPresented: $deleting) {
            Button("Cancel", role: .cancel) {}
            Button("Delete", role: .destructive) { mic.editProfiles { $0.deleteCurrent() } }
        } message: {
            Text("This removes the profile and its shortcuts from \(mic.source.modelName) on this Mac.")
        }
    }

    private func editName(duplicate: Bool) {
        model.stopRecording()
        duplicating = duplicate
        name = duplicate ? "\(mic.profile.name.prefix(35)) copy" : mic.profile.name
        naming = true
    }
}
