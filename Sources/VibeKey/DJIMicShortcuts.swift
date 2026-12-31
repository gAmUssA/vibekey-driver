import SwiftUI
import VibeKeyCore

struct DJIMicShortcuts: View {
    let model: ControlCenterModel
    private var mic: DJIMicController { model.dji }
    private var profile: DJIMicProfile { mic.profile }

    var body: some View {
        Form {
            Section {
                DJIMicProfilePicker(model: model)
                Picker("Button mode", selection: Binding(get: { profile.mode }, set: { mode in
                    model.stopRecording()
                    mic.editProfiles { $0.setMode(mode) }
                })) {
                    ForEach(DJIMicMode.allCases, id: \.self) { Text($0.title).tag($0) }
                }
                .labelsHidden()
                .pickerStyle(.segmented)
                .padding(.vertical, 1)
            } footer: {
                FooterText(explanation).font(.callout).foregroundStyle(.secondary)
            }
            Section {
                ForEach(profile.actions, id: \.self) { action in
                    DJIMicShortcutRow(model: model, gesture: action)
                }
            } footer: {
                FooterText("Click keys to record. Use the arrow for presets or to type a shortcut.")
                    .font(.callout).foregroundStyle(.secondary)
            }
            if profile.mode == .multiTap && !profile.hasMultipleTaps {
                Section {
                    LabeledContent("Double tap to undo, triple tap to redo") {
                        Button("Assign Both") {
                            model.stopRecording()
                            mic.editProfiles {
                                $0.set("cmd+z", for: .double)
                                $0.set("shift+cmd+z", for: .triple)
                            }
                        }
                    }
                }
            }
            if profile.mode == .timedSelector {
                Section {
                    Picker("Beat order", selection: setting(\.order)) {
                        ForEach(DJIBeatOrder.allCases, id: \.self) { order in
                            Text(order.actions.map(\.title).joined(separator: " → ")).tag(order)
                        }
                    }
                    Picker("Beat length", selection: setting(\.pace)) {
                        ForEach(DJISelectorPace.allCases, id: \.self) { pace in
                            Text("\(String(describing: pace).capitalized) · \(pace.rawValue) ms").tag(pace)
                        }
                    }
                    tintPicker
                }
            } else if profile.mode == .multiTap && mic.source == .miniUSB {
                Section {
                    Label("Rapid taps can switch the Mic Mini’s connection mode. Try Timed Selector if that happens.",
                          systemImage: "exclamationmark.triangle")
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .formStyle(.grouped)
    }

    private var explanation: String {
        switch profile.mode {
        case .dictationOnly:
            "Press Link once to start dictation and again to stop. Match the toggle shortcut in your dictation app."
        case .multiTap:
            profile.hasMultipleTaps
                ? "Tap about half a second apart. VibeKey waits 0.8 seconds for the next tap."
                : "Only single tap is assigned. Choose the extra shortcuts below."
        case .timedSelector:
            "Press Link to open, then again to choose. Wait to cancel. " +
                "Send presses \(KeyLabel.symbols(profile[.send])) in the active app."
        }
    }

    private func setting<Value>(_ key: WritableKeyPath<DJISelectorSettings, Value>) -> Binding<Value> {
        Binding(get: { profile.selector[keyPath: key] }, set: { value in
            model.stopRecording()
            mic.editProfiles { $0.configureSelector { $0[keyPath: key] = value } }
        })
    }

    private var tintPicker: some View {
        LabeledContent("Highlight color") {
            HStack(spacing: 10) {
                ForEach(DJISelectorTint.allCases, id: \.self) { tint in
                    let selected = profile.selector.tint == tint
                    Button {
                        setting(\.tint).wrappedValue = tint
                    } label: {
                        Circle().fill(tint.color).frame(width: 21, height: 21)
                            .overlay {
                                if selected {
                                    Image(systemName: "checkmark").font(.caption.bold()).foregroundStyle(.white)
                                }
                            }
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(tint.rawValue.capitalized)
                    .accessibilityAddTraits(selected ? [.isSelected] : [])
                    .help(tint == .system ? "System accent color" : tint.rawValue.capitalized)
                }
            }
        }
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
        HStack {
            Picker("\(mic.source.modelName) profile", selection: Binding(get: { mic.profile.name }, set: { choice in
                model.stopRecording()
                mic.editProfiles { $0.select(choice) }
            })) {
                ForEach(mic.profiles.items, id: \.name) { profile in
                    Text(profile.name).tag(profile.name)
                }
            }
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
            Text("Choose a unique name up to 40 characters for this \(mic.source.modelName) profile.")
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
        name = duplicate ? "\(mic.profile.name) copy" : mic.profile.name
        naming = true
    }
}

struct DJIMicShortcutRow: View {
    let model: ControlCenterModel
    let gesture: DJIAction
    private var mic: DJIMicController { model.dji }
    private var shortcut: String { mic.profile[gesture] }
    private var title: String { mic.profile.title(for: gesture) }
    @State private var typing = false
    @State private var draft = ""

    var body: some View {
        let recording = model.recording == .djiShortcut(gesture)
        HStack(spacing: 10) {
            Image(systemName: gesture.symbol(in: mic.profile.mode))
                .foregroundStyle(.secondary)
                .frame(width: 18)
                .accessibilityHidden(true)
            if mic.profile.mode == .timedSelector, let index = mic.profile.actions.firstIndex(of: gesture) {
                Text("Beat \(index + 1)").foregroundStyle(.secondary)
            }
            Text(title).fontWeight(.medium)
            Spacer(minLength: 4)
            Button {
                if recording { model.stopRecording() } else { model.startRecording(.djiShortcut(gesture)) }
            } label: {
                if recording {
                    Text("Press keys…").foregroundStyle(Color.accentColor)
                } else {
                    DJIKeycaps(text: shortcut)
                }
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Record \(title.lowercased()) shortcut")
            .accessibilityValue(recording ? "Recording keys" : shortcut.isEmpty ? "No action" : shortcut)
            .help(recording ? "Press keys or Esc to cancel" : "Record a shortcut")
            presets.popover(isPresented: $typing, arrowEdge: .bottom) { shortcutEditor }
        }
        .frame(minHeight: 24)
        .disabled(mic.enabled)
    }

    private var presets: some View {
        Menu {
            Button("Type Shortcut…") {
                model.stopRecording()
                draft = shortcut
                typing = true
            }
            if gesture == .send { Button("↩  Return") { set("return") } }
            if gesture.optional {
                Button("No Action") { set("") }
                Divider()
            }
            Button("⌃⌥ Space   Dictation") { set(DJIMicProfile.defaultShortcut) }
            Button("⌃⌥ D") { set("ctrl+option+d") }
            Button("⌘ Z   Undo") { set("cmd+z") }
            Button("⇧⌘ Z   Redo") { set("shift+cmd+z") }
            Menu("Function Keys") {
                ForEach(1...20, id: \.self) { number in
                    Button("F\(number)") { set("f\(number)") }
                }
            }
        } label: {
            Image(systemName: "chevron.down.circle")
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .fixedSize()
        .help("Type a shortcut or choose a preset")
        .accessibilityLabel("Options for \(title.lowercased())")
    }

    private func set(_ key: String) {
        model.stopRecording()
        mic.setShortcut(key, for: gesture)
    }

    private var shortcutEditor: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("\(title) shortcut").font(.headline)
            TextField("ctrl+option+space", text: $draft)
                .textFieldStyle(.roundedBorder)
                .accessibilityLabel("Shortcut name")
            Text(gesture == .send
                 ? "Use return, a function key or a chord like cmd+return."
                 : "Use Control, Option or Command with a key, or F1–F20. Try ctrl+option+d or f18.")
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            HStack {
                if gesture.optional {
                    Button("Clear") { draft = "" }
                } else {
                    Button("Reset") { draft = defaultValue }
                }
                Spacer()
                Button("Cancel") { typing = false }.keyboardShortcut(.cancelAction)
                Button("Save") {
                    set(draft)
                    typing = false
                }
                .keyboardShortcut(.defaultAction)
                .disabled(!canSave)
            }
        }
        .frame(width: 310)
        .padding()
    }

    private var defaultValue: String {
        switch gesture {
        case .send: "return"
        case .undo: "cmd+z"
        default: DJIMicProfile.defaultShortcut
        }
    }

    private var canSave: Bool {
        if draft.isEmpty { return gesture.optional && !shortcut.isEmpty }
        guard let normalized = DJIMicProfile.shortcut(draft, for: gesture) else { return false }
        return normalized != shortcut
    }
}
