import AppKit
import SwiftUI
import VibeKeyCore

/// Colours from DESIGN.md. Only the drawn device uses them; everything else is system semantic colour.
enum Palette {
    static let violet = Color(red: 0x8B / 255, green: 0x5C / 255, blue: 0xF6 / 255)
    static let cyan = Color(red: 0x38 / 255, green: 0xBD / 255, blue: 0xF8 / 255)
    static let mint = Color(red: 0x34 / 255, green: 0xD3 / 255, blue: 0x99 / 255)
    static let coral = Color(red: 0xF8 / 255, green: 0x71 / 255, blue: 0x71 / 255)
    static let metalLight = Color(red: 0xC9 / 255, green: 0xCC / 255, blue: 0xD1 / 255)
    static let metalDark = Color(red: 0x8E / 255, green: 0x92 / 255, blue: 0x98 / 255)

    static func body(_ scheme: ColorScheme) -> [Color] {
        scheme == .dark
            ? [Color(red: 0x3A / 255, green: 0x3C / 255, blue: 0x40 / 255), Color(red: 0x23 / 255, green: 0x24 / 255, blue: 0x27 / 255)]
            : [Color(red: 0xF4 / 255, green: 0xF5 / 255, blue: 0xF7 / 255), Color(red: 0xE2 / 255, green: 0xE4 / 255, blue: 0xE9 / 255)]
    }
}

struct ControlCenterView: View {
    @Bindable var model: ControlCenterModel

    var body: some View {
        HStack(spacing: 0) {
            DeviceStage(model: model)
                .frame(width: 440)
            Divider()
            InspectorView(model: model)
                .frame(minWidth: 460)
        }
        .frame(minWidth: 920, minHeight: 700)
    }
}

// MARK: - Device

struct DeviceStage: View {
    @Bindable var model: ControlCenterModel

    var body: some View {
        VStack(spacing: 0) {
            PresetBar(model: model)
                .padding(.top, 44)
                .padding(.horizontal, 16)
            Spacer(minLength: 16)
            DeviceDrawing(model: model)
            Spacer(minLength: 24)
            StatusFooter(model: model)
        }
        .frame(maxHeight: .infinity)
        .background(Color.primary.opacity(0.045))
    }
}

struct DeviceDrawing: View {
    @Bindable var model: ControlCenterModel
    @Environment(\.colorScheme) private var systemScheme

    private var scheme: ColorScheme {
        switch model.finish {
        case .system: systemScheme
        case .black: .dark
        case .white: .light
        }
    }

    /// Width of the device body; the turn affordances and key labels sit outside it.
    static let bodyWidth: CGFloat = 204

    var body: some View {
        VStack(spacing: 16) {
            MicrophoneGrille()
            DialAssembly(model: model)
            PushKey(model: model, control: .mic, symbol: "mic.fill", tint: .primary)
            PushKey(model: model, control: .check, symbol: "checkmark", tint: Palette.mint)
            PushKey(model: model, control: .cancel, symbol: "xmark", tint: Palette.coral)
        }
        .padding(.top, 22)
        .padding(.bottom, 26)
        // Keys, labels and glyphs follow the device finish, not the window.
        .environment(\.colorScheme, scheme)
        .background {
            RoundedRectangle(cornerRadius: 54, style: .continuous)
                .fill(LinearGradient(colors: Palette.body(scheme), startPoint: .top, endPoint: .bottom))
                .overlay {
                    RoundedRectangle(cornerRadius: 54, style: .continuous)
                        .strokeBorder(.white.opacity(scheme == .dark ? 0.08 : 0.7), lineWidth: 1)
                }
                // The device is the one lifted object on the stage.
                .shadow(color: .black.opacity(scheme == .dark ? 0.5 : 0.18), radius: 22, y: 14)
                .frame(width: Self.bodyWidth)
        }
    }
}

/// The built-in microphone: not a control, drawn so the device reads true to life.
struct MicrophoneGrille: View {
    var body: some View {
        Canvas { context, size in
            for row in 0..<2 {
                for column in 0..<7 {
                    let x = 6 + CGFloat(column) * 8 + (row == 1 ? 4 : 0)
                    let y = 4 + CGFloat(row) * 7
                    context.fill(Path(ellipseIn: CGRect(x: x, y: y, width: 3.2, height: 3.2)), with: .color(.primary.opacity(0.45)))
                }
            }
        }
        .frame(width: 66, height: 17)
        .background(Capsule().fill(.primary.opacity(0.06)))
        .accessibilityLabel("Microphone")
    }
}

/// A round key on the device. Sinks while the physical key is held; outlined when selected.
struct PushKey: View {
    @Bindable var model: ControlCenterModel
    let control: DeviceControl
    let symbol: String
    let tint: Color
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let isPressed = model.pressed.contains(control)
        let isSelected = model.selected == control
        Button { model.selected = control } label: {
            ZStack {
                    Circle()
                        .fill(LinearGradient(colors: Palette.body(scheme).reversed(), startPoint: .top, endPoint: .bottom))
                        .frame(width: 58, height: 58)
                        .shadow(color: .black.opacity(isPressed ? 0.05 : 0.3), radius: isPressed ? 1 : 4, y: isPressed ? 0 : 3)
                    Image(systemName: symbol)
                        .font(.system(size: 22, weight: .semibold))
                        .foregroundStyle(tint)
                }
                .scaleEffect(isPressed && !reduceMotion ? 0.9 : 1)
                .opacity(isPressed && reduceMotion ? 0.6 : 1)
                .overlay {
                    Circle()
                        .strokeBorder(Color.accentColor, lineWidth: 2.5)
                        .padding(-6)
                        .opacity(isSelected ? 1 : 0)
                }
                .contentShape(Circle())
        }
        // Label sits just outside the device's right edge, level with the key.
        .overlay(alignment: .leading) {
            Keycap(text: model.bindings[control]?.text, compact: true)
                .fixedSize()
                .offset(x: 58 + (DeviceDrawing.bodyWidth - 58) / 2 + 14)
        }
        .buttonStyle(.plain)
        .animation(.spring(duration: 0.18), value: isPressed)
        .accessibilityLabel(control.title)
        .accessibilityValue(model.bindings[control]?.text.map(KeyLabel.symbols) ?? "unassigned")
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

struct DialAssembly: View {
    @Bindable var model: ControlCenterModel

    var body: some View {
        HStack(spacing: 22) {
            TurnSide(model: model, control: .dialLeft, symbol: "arrow.counterclockwise")
            Dial(model: model)
            TurnSide(model: model, control: .dialRight, symbol: "arrow.clockwise")
        }
    }
}

/// Selects a turn direction; the dial itself is the press control.
struct TurnSide: View {
    @Bindable var model: ControlCenterModel
    let control: DeviceControl
    let symbol: String

    var body: some View {
        let isSelected = model.selected == control
        Button { model.selected = control } label: {
            VStack(spacing: 8) {
                Image(systemName: symbol)
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(isSelected ? Color.accentColor : .secondary)
                    .frame(width: 34, height: 34)
                    .background(Circle().strokeBorder(isSelected ? Color.accentColor : .secondary.opacity(0.35), lineWidth: isSelected ? 2 : 1))
                Keycap(text: model.bindings[control]?.text, compact: true)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(control.title)
        .accessibilityValue(model.bindings[control]?.text.map(KeyLabel.symbols) ?? "unassigned")
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

/// Knurled aluminium dial with the signature ring; the ring flashes toward the turn direction on each detent.
struct Dial: View {
    @Bindable var model: ControlCenterModel
    @State private var flash = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let isSelected = model.selected == .dialClick
        let isPressed = model.pressed.contains(.dialClick)
        Button { model.selected = .dialClick } label: {
            ZStack {
                Circle()
                    .stroke(AngularGradient(colors: [Palette.violet, Palette.cyan, Palette.violet], center: .center),
                            lineWidth: 5)
                    .frame(width: 156, height: 156)
                    .blur(radius: flash ? 3 : 1.5)
                    .opacity(flash ? 1 : 0.55)
                    .rotationEffect(.degrees(flash && !reduceMotion ? Double(model.dialDirection) * 40 : 0))
                Knurl()
                    .frame(width: 138, height: 138)
                Circle()
                    .fill(AngularGradient(colors: [Palette.metalLight, Palette.metalDark, Palette.metalLight,
                                                   Palette.metalDark, Palette.metalLight], center: .center))
                    .frame(width: 112, height: 112)
                    .shadow(color: .black.opacity(0.25), radius: 2, y: 1)
                    .scaleEffect(isPressed && !reduceMotion ? 0.95 : 1)
                Circle()
                    .strokeBorder(Color.accentColor, lineWidth: 2.5)
                    .frame(width: 172, height: 172)
                    .opacity(isSelected ? 1 : 0)
            }
            .frame(width: 176, height: 176)
            .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .animation(.spring(duration: 0.18), value: isPressed)
        .onChange(of: model.dialPulse) {
            withAnimation(.easeOut(duration: 0.08)) { flash = true }
            withAnimation(.easeOut(duration: 0.45).delay(0.1)) { flash = false }
        }
        .overlay(alignment: .bottom) {
            Keycap(text: model.bindings[.dialClick]?.text, compact: true).offset(y: 20)
        }
        .padding(.bottom, 16)
        .accessibilityLabel("Dial click")
        .accessibilityValue(model.bindings[.dialClick]?.text.map(KeyLabel.symbols) ?? "unassigned")
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

struct Knurl: View {
    var body: some View {
        Canvas { context, size in
            let center = CGPoint(x: size.width / 2, y: size.height / 2)
            let outer = size.width / 2
            context.fill(Path(ellipseIn: CGRect(origin: .zero, size: size)),
                         with: .linearGradient(Gradient(colors: [Palette.metalDark, Palette.metalLight.opacity(0.6)]),
                                               startPoint: .zero, endPoint: CGPoint(x: size.width, y: size.height)))
            for index in 0..<96 {
                let angle = Double(index) / 96 * 2 * .pi
                var line = Path()
                line.move(to: CGPoint(x: center.x + cos(angle) * (outer - 11), y: center.y + sin(angle) * (outer - 11)))
                line.addLine(to: CGPoint(x: center.x + cos(angle) * (outer - 1), y: center.y + sin(angle) * (outer - 1)))
                context.stroke(line, with: .color(.black.opacity(0.35)), lineWidth: 1)
            }
        }
    }
}

struct Keycap: View {
    let text: String?
    var compact = false

    var body: some View {
        Text(text.map(KeyLabel.symbols) ?? "—")
            .font(.system(size: compact ? 10.5 : 15, weight: .semibold, design: .monospaced))
            .foregroundStyle(.secondary)
            .padding(.horizontal, compact ? 6 : 10)
            .padding(.vertical, compact ? 2 : 6)
            .background(RoundedRectangle(cornerRadius: compact ? 5 : 7, style: .continuous).fill(.quaternary))
    }
}

/// One click sets up the whole device for an agent; confirms first because it writes to the device.
struct PresetBar: View {
    @Bindable var model: ControlCenterModel
    @State private var pending: Preset?

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text("Preset").foregroundStyle(.secondary)
                Menu(model.preset.flatMap(Presets.named)?.title ?? "Custom") {
                    ForEach(Presets.all) { preset in
                        Button(preset.title) { pending = preset }
                    }
                }
                .fixedSize()
                .disabled(model.installingPreset || !model.connected || model.ulanziRunning)
                Spacer()
                if model.installingPreset { ProgressView().controlSize(.small) }
            }
            if let progress = model.presetProgress {
                Text(progress).font(.caption).foregroundStyle(.secondary).lineLimit(2)
            }
        }
        .confirmationDialog(
            "Apply the \(pending?.title ?? "") preset?",
            isPresented: Binding(get: { pending != nil }, set: { if !$0 { pending = nil } }),
            presenting: pending
        ) { preset in
            Button("Apply to Device") { model.applyPreset(preset) }
            Button("Cancel", role: .cancel) {}
        } message: { preset in
            Text(preset.summary + "\n\nWrites all six keys to the VibeKey and replaces their actions. Your current config is kept as config.json.bak.")
        }
    }
}

struct FooterText: View {
    let text: String
    init(_ text: String) { self.text = text }

    var body: some View {
        Text(text)
            .multilineTextAlignment(.leading)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct StatusFooter: View {
    @Bindable var model: ControlCenterModel

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Label {
                    Text(model.connected ? "Connected" : "VibeKey not connected — plug it in")
                        .help("Press a control on the VibeKey to select it here")
                } icon: {
                    Circle().fill(model.connected ? Palette.mint : .secondary).frame(width: 8, height: 8)
                }
                Spacer()
                if model.connected, let battery = model.battery {
                    Label(battery.text, systemImage: battery.symbolName)
                        .foregroundStyle(.secondary)
                        .accessibilityLabel("Battery \(battery.text)")
                }
                Picker("Finish", selection: $model.finish) {
                    ForEach(ControlCenterModel.Finish.allCases, id: \.self) { Text($0.title).tag($0) }
                }
                .labelsHidden()
                .pickerStyle(.menu)
                .controlSize(.small)
                .fixedSize()
                .help("Device finish")
            }
            if model.ulanziRunning {
                HStack(alignment: .firstTextBaseline) {
                    Label("Ulanzi Studio is running and overrides bindings.", systemImage: "exclamationmark.triangle.fill")
                        .foregroundStyle(.orange)
                    Spacer()
                    Button("Quit It") { model.quitUlanziStudio() }
                        .controlSize(.small)
                }
            }
        }
        .font(.callout)
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

// MARK: - Inspector

struct InspectorView: View {
    @Bindable var model: ControlCenterModel

    var body: some View {
        let control = model.selected
        Form {
            Section {
                HStack(spacing: 12) {
                    Image(systemName: control.symbol)
                        .font(.system(size: 20, weight: .semibold))
                        .foregroundStyle(control.tint)
                        .frame(width: 40, height: 40)
                        .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(.quaternary))
                    VStack(alignment: .leading, spacing: 2) {
                        Text(control.title).font(.title2.weight(.semibold))
                        Text(control.role).foregroundStyle(.secondary)
                    }
                }
                .padding(.vertical, 4)
            }

            Section {
                SendsRow(model: model, control: control)
            } header: {
                Text("Device sends")
            } footer: {
                FooterText(control == .mic
                    ? "Stored on the VibeKey. This chord also reaches every app, which is how your dictation app's push-to-talk sees it."
                    : "Stored on the VibeKey. Keys that type nothing on their own (F13–F20) reach only VibeKey.")
            }

            Section {
                ForEach(model.gestures(for: control), id: \.self) { gesture in
                    GestureRow(model: model, control: control, gesture: gesture)
                }
            } header: {
                Text("VibeKey does")
            } footer: {
                FooterText(model.holdsKeystroke(control)
                    ? "The shortcut goes down when you press \(control.title) and up when you release it. It uses the whole press, so double-tap and hold are off."
                    : "Agent actions answer Claude Code and Codex command prompts in Rex. Any other prompt, like folder trust, is brought to the front, never answered blind.")
            }

            Section {
                Button("Open config.json") { NSWorkspace.shared.open(configURL) }
                    .buttonStyle(.link)
            }

            if let error = model.configError {
                Section {
                    Label(error, systemImage: "exclamationmark.octagon.fill").foregroundStyle(.red)
                }
            }
        }
        .formStyle(.grouped)
    }
}

struct SendsRow: View {
    @Bindable var model: ControlCenterModel
    let control: DeviceControl

    var body: some View {
        let state = model.writeStates[control] ?? .idle
        let draft = model.draft(for: control)
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 10) {
                KeyRecorder(model: model, target: .binding(control), text: draft)
                PresetMenu { model.drafts[control] = $0; model.writeStates[control] = .idle }
                Spacer()
                Button(state == .writing ? "Writing…" : "Write to Device") { model.write(control) }
                    .buttonStyle(.borderedProminent)
                    .disabled(state == .writing || draft.isEmpty || model.ulanziRunning || !model.connected)
                    .keyboardShortcut(.defaultAction)
            }
            Toggle("Keep config.json in sync", isOn: $model.syncConfig)
            switch state {
            case .idle, .writing:
                EmptyView()
            case let .done(message):
                Label(message, systemImage: "checkmark.circle.fill").foregroundStyle(Palette.mint)
            case let .failed(message):
                Label(message, systemImage: "xmark.octagon.fill").foregroundStyle(.red)
            }
        }
        .padding(.vertical, 4)
    }
}

/// Click, then press a key combination. Esc cancels.
struct KeyRecorder: View {
    @Bindable var model: ControlCenterModel
    let target: ControlCenterModel.RecordingTarget
    let text: String

    var body: some View {
        let isRecording = model.recording == target
        Button {
            isRecording ? model.stopRecording() : model.startRecording(target)
        } label: {
            Group {
                if isRecording {
                    Text(model.liveModifiers.isEmpty ? "Press keys…" : KeyLabel.symbols(modifierText + "+…"))
                        .foregroundStyle(Color.accentColor)
                } else {
                    Text(text.isEmpty ? "Click to record" : KeyLabel.symbols(text))
                        .foregroundStyle(text.isEmpty ? .secondary : .primary)
                }
            }
            .font(.system(size: 15, weight: .semibold, design: .monospaced))
            .frame(minWidth: 150)
            .padding(.horizontal, 12)
            .padding(.vertical, 7)
            .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(.background))
            .overlay {
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .strokeBorder(isRecording ? Color.accentColor : Color.secondary.opacity(0.3), lineWidth: isRecording ? 2 : 1)
            }
        }
        .buttonStyle(.plain)
        .help(isRecording ? "Press a key combination, or Esc to cancel" : "Click, then press keys")
        .accessibilityLabel(isRecording ? "Recording keys" : "Key binding \(text)")
    }

    private var modifierText: String {
        var parts: [String] = []
        if model.liveModifiers.contains(.function) { parts.append("fn") }
        if model.liveModifiers.contains(.control) { parts.append("ctrl") }
        if model.liveModifiers.contains(.option) { parts.append("option") }
        if model.liveModifiers.contains(.shift) { parts.append("shift") }
        if model.liveModifiers.contains(.command) { parts.append("cmd") }
        return parts.joined(separator: "+")
    }
}

/// Keys that can't be recorded (Esc) and the inert F-keys, one click away.
struct PresetMenu: View {
    let choose: (String) -> Void

    var body: some View {
        Menu {
            Section("Inert keys") {
                ForEach(13...20, id: \.self) { n in Button("F\(n)") { choose("f\(n)") } }
            }
            Section("Typing keys") {
                Button("Return") { choose("return") }
                Button("Escape") { choose("escape") }
                Button("Space") { choose("space") }
                Button("⌃⌥ Space (dictation)") { choose("ctrl+option+space") }
            }
        } label: {
            Text("Common Keys")
        }
        .menuStyle(.borderlessButton)
        .fixedSize()
        .help("Common keys")
    }
}

struct GestureRow: View {
    @Bindable var model: ControlCenterModel
    let control: DeviceControl
    let gesture: VibeKeyCore.Gesture
    @State private var command = ""

    private enum Choice: Hashable { case none, agent(AgentCommand), keystroke, holdKeystroke, shell }

    var body: some View {
        let action = model.actions[control]?[gesture]
        VStack(alignment: .leading, spacing: 8) {
            Picker(gesture.title(for: control), selection: Binding(get: { choice(action) }, set: { apply($0, current: action) })) {
                Text("Nothing").tag(Choice.none)
                Divider()
                ForEach(AgentCommand.allCases, id: \.self) { Text($0.summary).tag(Choice.agent($0)) }
                Divider()
                Text("Press a shortcut…").tag(Choice.keystroke)
                if gesture == .tap, control.gestures.count > 1 {
                    Text("Hold a shortcut while pressed…").tag(Choice.holdKeystroke)
                }
                Text("Run a shell command…").tag(Choice.shell)
            }
            switch action {
            case let .keystroke(keystroke):
                shortcutRow(keystroke, target: .keystroke(control, gesture))
            case let .holdKeystroke(keystroke):
                shortcutRow(keystroke, target: .holdKeystroke(control))
            case let .shell(current):
                TextField("Command", text: $command, prompt: Text("rex focus next --wrap"))
                    .font(.system(.body, design: .monospaced))
                    .onAppear { command = current }
                    .onChange(of: current) { command = current }
                    .onSubmit { if !command.isEmpty { model.setAction(.shell(command), for: control, gesture: gesture) } }
            default:
                EmptyView()
            }
        }
    }

    private func shortcutRow(_ keystroke: Keystroke, target: ControlCenterModel.RecordingTarget) -> some View {
        HStack {
            Text("Shortcut").foregroundStyle(.secondary)
            Spacer()
            KeyRecorder(model: model, target: target,
                        text: Keystroke.describe(keyCode: keystroke.keyCode, modifiers: keystroke.modifiers) ?? "")
        }
    }

    private func choice(_ action: Action?) -> Choice {
        switch action {
        case .none: .none
        case let .agent(command, _): .agent(command)
        case .keystroke: .keystroke
        case .holdKeystroke: .holdKeystroke
        case .shell: .shell
        }
    }

    private func apply(_ choice: Choice, current: Action?) {
        switch choice {
        case .none: model.setAction(nil, for: control, gesture: gesture)
        case let .agent(command):
            // Keep the action's agent scope; new agent actions follow the applied preset's scope.
            let app: String? = if case let .agent(_, app) = current { app } else { model.presetApp }
            model.setAction(.agent(command, app: app), for: control, gesture: gesture)
        case .keystroke:
            if case .keystroke = current { return }
            model.startRecording(.keystroke(control, gesture))
        case .holdKeystroke:
            if case .holdKeystroke = current { return }
            model.startRecording(.holdKeystroke(control))
        case .shell:
            if case .shell = current { return }
            model.setAction(.shell("rex focus next --wrap"), for: control, gesture: gesture)
        }
    }
}

extension DeviceControl {
    var symbol: String {
        switch self {
        case .mic: "mic.fill"
        case .check: "checkmark"
        case .cancel: "xmark"
        case .dialClick: "smallcircle.filled.circle"
        case .dialRight: "arrow.clockwise"
        case .dialLeft: "arrow.counterclockwise"
        }
    }

    var tint: Color {
        switch self {
        case .check: Palette.mint
        case .cancel: Palette.coral
        default: .primary
        }
    }

    var role: String {
        switch self {
        case .mic: "Key below the dial"
        case .check: "Key below the mic key"
        case .cancel: "Bottom key"
        case .dialClick: "Press the dial"
        case .dialRight: "Turn the dial clockwise, one step"
        case .dialLeft: "Turn the dial counter-clockwise, one step"
        }
    }
}

extension VibeKeyCore.Gesture {
    func title(for control: DeviceControl) -> String {
        switch (self, control) {
        case (.tap, .dialLeft), (.tap, .dialRight): "Each step"
        case (.tap, _): "Tap"
        case (.doubleTap, _): "Double-tap"
        case (.hold, _): "Hold"
        }
    }
}

@MainActor
final class ControlCenterWindowController {
    let model: ControlCenterModel
    private var window: NSWindow?

    init(onConfigChanged: @escaping () -> Void) {
        model = ControlCenterModel(onConfigChanged: onConfigChanged)
    }

    func show() {
        model.loadConfig()
        model.refreshUlanziRunning()
        if window == nil {
            let controller = NSHostingController(rootView: ControlCenterView(model: model))
            let window = NSWindow(contentViewController: controller)
            window.title = "VibeKey"
            window.styleMask = [.titled, .closable, .miniaturizable, .fullSizeContentView]
            window.titlebarAppearsTransparent = true
            window.isReleasedWhenClosed = false
            window.setContentSize(NSSize(width: 960, height: 720))
            window.center()
            self.window = window
        }
        NSApp.activate()
        window?.makeKeyAndOrderFront(nil)
    }
}
