import AppKit
import SwiftUI
import VibeKeyCore

/// Colours from DESIGN.md. Only the drawn device uses them; everything else is system semantic colour.
enum Palette {
    static let violet = Color(red: 0x8B / 255, green: 0x5C / 255, blue: 0xF6 / 255)
    static let cyan = Color(red: 0x38 / 255, green: 0xBD / 255, blue: 0xF8 / 255)
    static func mint(_ scheme: ColorScheme) -> Color {
        scheme == .light
            ? Color(red: 0x16 / 255, green: 0x84 / 255, blue: 0x5E / 255)
            : Color(red: 0x34 / 255, green: 0xD3 / 255, blue: 0x99 / 255)
    }
    static func coral(_ scheme: ColorScheme) -> Color {
        scheme == .light
            ? Color(red: 0xC6 / 255, green: 0x44 / 255, blue: 0x44 / 255)
            : Color(red: 0xF8 / 255, green: 0x71 / 255, blue: 0x71 / 255)
    }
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
    static let initialSize = NSSize(width: 952, height: 654)
    static let minimumSize = NSSize(width: 876, height: 608)
    // The drawing has a physical scale. Keep its controls alongside the editor even on tall displays.
    static let maximumSize = NSSize(width: 1_120, height: 784)

    var body: some View {
        HStack(spacing: 0) {
            DeviceStage(model: model)
                .frame(width: 416)
            Divider()
            InspectorView(model: model)
                .frame(minWidth: 459, maxHeight: Self.maximumSize.height)
        }
        .frame(minWidth: Self.minimumSize.width, minHeight: Self.minimumSize.height)
        .background(Color(nsColor: .windowBackgroundColor))
    }
}

// MARK: - Device

struct DeviceStage: View {
    @Bindable var model: ControlCenterModel

    var body: some View {
        VStack(spacing: 0) {
            PresetBar(model: model)
                .padding(.top, 18)
                .padding(.horizontal, 20)
            Spacer(minLength: 10)
            DeviceDrawing(model: model)
            Spacer(minLength: 14)
            ControlReceiverStatus(model: model)
        }
        .frame(maxHeight: ControlCenterView.maximumSize.height)
        .frame(maxHeight: .infinity)
        .background(Color.primary.opacity(0.035))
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
            MicrophoneGrille().environment(\.colorScheme, scheme)
            DialAssembly(model: model, finish: scheme)
            PushKey(model: model, control: .mic, symbol: "mic.fill", tint: .primary, finish: scheme)
            PushKey(model: model, control: .check, symbol: "checkmark", tint: Palette.mint(scheme), finish: scheme)
            PushKey(model: model, control: .cancel, symbol: "xmark", tint: Palette.coral(scheme), finish: scheme)
        }
        .padding(.top, 22)
        .padding(.bottom, 26)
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
        .accessibilityHidden(true)
    }
}

/// A round key on the device. Sinks while the physical key is held; outlined when selected.
struct PushKey: View {
    @Bindable var model: ControlCenterModel
    let control: DeviceControl
    let symbol: String
    let tint: Color
    let finish: ColorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let isPressed = model.pressed.contains(control)
        let isSelected = model.selected == control
        Button { model.selected = control } label: {
            ZStack {
                    Circle()
                        .fill(LinearGradient(colors: Palette.body(finish).reversed(),
                                             startPoint: .top, endPoint: .bottom))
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
                .environment(\.colorScheme, finish)
        }
        // The labels are on the stage. Their contrast follows the window, independent of the pad finish.
        .overlay(alignment: .leading) {
            Keycap(text: model.padBinding(control)?.text)
                .frame(width: 92)
                .offset(x: 29 + DeviceDrawing.bodyWidth / 2 + 2)
                .allowsHitTesting(false)
        }
        .buttonStyle(.plain)
        .animation(reduceMotion ? nil : .spring(duration: 0.18), value: isPressed)
        .accessibilityLabel(control.title)
        .accessibilityValue(model.padBinding(control)?.text.map(KeyLabel.symbols) ?? "unassigned")
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .accessibilityRemoveTraits(isSelected ? [] : .isSelected)
    }
}

struct DialAssembly: View {
    @Bindable var model: ControlCenterModel
    let finish: ColorScheme

    var body: some View {
        HStack(spacing: 16) {
            TurnSide(model: model, control: .dialLeft, symbol: "arrow.counterclockwise")
            Dial(model: model).environment(\.colorScheme, finish)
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
                    .foregroundStyle(isSelected ? Color.accentColor : .primary)
                    .frame(width: 38, height: 38)
                    .background(Circle().strokeBorder(isSelected ? Color.accentColor : .secondary.opacity(0.35), lineWidth: isSelected ? 2 : 1))
                Keycap(text: model.padBinding(control)?.text).frame(width: 92)
            }
            .frame(width: 92)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(control.title)
        .accessibilityValue(model.padBinding(control)?.text.map(KeyLabel.symbols) ?? "unassigned")
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .accessibilityRemoveTraits(isSelected ? [] : .isSelected)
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
        .animation(reduceMotion ? nil : .spring(duration: 0.18), value: isPressed)
        .onChange(of: model.dialPulse) {
            withAnimation(.easeOut(duration: 0.08)) { flash = true }
            withAnimation(.easeOut(duration: 0.45).delay(0.1)) { flash = false }
        }
        .overlay(alignment: .bottom) {
            Keycap(text: model.padBinding(.dialClick)?.text).offset(y: 19)
        }
        .padding(.bottom, 16)
        .accessibilityLabel("Dial click")
        .accessibilityValue(model.padBinding(.dialClick)?.text.map(KeyLabel.symbols) ?? "unassigned")
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .accessibilityRemoveTraits(isSelected ? [] : .isSelected)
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

    var body: some View {
        Text(text.map(ShortcutKeycaps.compact) ?? "None")
            .font(.system(.callout, design: .monospaced, weight: .medium))
            .foregroundStyle(.primary)
            .lineLimit(1)
            .minimumScaleFactor(0.8)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, 6)
            .padding(.vertical, 3)
            .background(.primary.opacity(0.075), in: RoundedRectangle(cornerRadius: 5))
            .accessibilityHidden(true)
    }
}

/// One click sets up the whole device for an agent; confirms first because it writes to the device.
struct PresetBar: View {
    @Bindable var model: ControlCenterModel
    @State private var pending: Preset?

    var body: some View {
        HStack(spacing: 8) {
            Text("Preset")
            Menu(model.preset.flatMap(Presets.named)?.title ?? "Custom") {
                ForEach(Presets.all) { preset in
                    Button(preset.title + "…") { pending = preset }
                }
            }
            .fixedSize()
            .disabled(!model.canWrite)
            .help("Choose a preset for all six controls")
            .accessibilityLabel("Pad preset")
            .accessibilityValue(model.preset.flatMap(Presets.named)?.title ?? "Custom")
            Spacer()
            Picker("Finish", selection: $model.finish) {
                ForEach(ControlCenterModel.Finish.allCases, id: \.self) { Text($0.title).tag($0) }
            }
            .pickerStyle(.menu)
            .fixedSize()
            .help("Change the drawing’s finish")
        }
        .confirmationDialog(
            "Apply the \(pending?.title ?? "") preset?",
            isPresented: Binding(get: { pending != nil }, set: { if !$0 { pending = nil } }),
            presenting: pending
        ) { preset in
            Button("Apply to Device") { model.applyPreset(preset) }
            Button("Cancel", role: .cancel) {}
        } message: { preset in
            Text(preset.summary + "\n\nThis writes all six pad shortcuts and replaces their Mac actions. " +
                 "VibeKey saves your current settings in config.json.bak.")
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
            window.title = "Customize VibeKey"
            window.styleMask = [.titled, .closable, .miniaturizable, .resizable]
            window.isReleasedWhenClosed = false
            window.contentMinSize = ControlCenterView.minimumSize
            window.contentMaxSize = ControlCenterView.maximumSize
            window.setContentSize(ControlCenterView.initialSize)
            window.center()
            self.window = window
        }
        NSApp.activate()
        window?.makeKeyAndOrderFront(nil)
    }
}
