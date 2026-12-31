import SwiftUI
import VibeKeyCore

struct DJIMicProfilePicker: View {
    let model: ControlCenterModel
    private var mic: DJIMicController { model.dji }
    @State private var naming = false
    @State private var duplicating = false
    @State private var deleting = false
    @State private var name = ""

    var body: some View {
        HStack {
            Picker("Profile", selection: Binding(get: { mic.profile.name }, set: { choice in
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
            .disabled(mic.listening)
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
    let gesture: DJITapGesture
    private var mic: DJIMicController { model.dji }
    private var shortcut: String { mic.profile[gesture] }
    @State private var typing = false
    @State private var draft = ""

    var body: some View {
        HStack {
            Text(gesture.title)
            Spacer()
            KeyRecorder(model: model, target: .djiShortcut(gesture), text: shortcut)
                .accessibilityLabel("\(gesture.title) shortcut")
                .accessibilityValue(model.recording == .djiShortcut(gesture)
                                     ? "Recording keys" : shortcut.isEmpty ? "No action" : shortcut)
                .accessibilityHint("Record the shortcut for \(gesture.title.lowercased())")
            Button("Type…") {
                model.stopRecording()
                draft = shortcut
                typing = true
            }
            .accessibilityLabel("Type \(gesture.title.lowercased()) shortcut")
            .popover(isPresented: $typing, arrowEdge: .bottom) { shortcutEditor }
            presets
        }
        .disabled(mic.listening)
    }

    private var presets: some View {
        Menu {
            if gesture != .single {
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
        .help("Choose a common shortcut")
        .accessibilityLabel("Options for \(gesture.title.lowercased())")
    }

    private func set(_ key: String) {
        model.stopRecording()
        mic.setShortcut(key, for: gesture)
    }

    private var shortcutEditor: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("\(gesture.title) shortcut").font(.headline)
            TextField("ctrl+option+space", text: $draft)
                .textFieldStyle(.roundedBorder)
                .accessibilityLabel("Shortcut name")
            Text("Use Control, Option or Command with a key, or F1–F20. Try ctrl+option+d or f18.")
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            HStack {
                if gesture != .single {
                    Button("Clear") { draft = "" }
                } else {
                    Button("Reset") { draft = DJIMicProfile.defaultShortcut }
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

    private var canSave: Bool {
        if draft.isEmpty { return gesture != .single && !shortcut.isEmpty }
        guard let normalized = DJIMicProfile.shortcut(draft) else { return false }
        return normalized != shortcut
    }
}
