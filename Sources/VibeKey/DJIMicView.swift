import SwiftUI
import VibeKeyCore

@MainActor
final class DJIMicWindowController: NSObject, NSWindowDelegate {
    private let model: ControlCenterModel
    private let window: NSWindow
    private let state = DJIMicWindowState()
    private let selector = DJISelectorPanel()

    init(model: ControlCenterModel) {
        self.model = model
        let view = DJIMicView(model: model, state: state)
        window = NSWindow(contentViewController: NSHostingController(rootView: view))
        super.init()
        window.title = "DJI Mic"
        window.styleMask = [.titled, .closable, .miniaturizable, .resizable]
        window.setContentSize(DJIMicView.initialSize)
        window.isReleasedWhenClosed = false
        window.delegate = self
        window.center()
        model.dji.selectorVisible = { [weak self] in self?.selector.visible == true }
        model.dji.showSelector = { [weak self] profile, phase in
            guard let self else { return }
            self.selector.present(profile, phase: phase, until: self.model.dji.gesture.beatEnd)
        }
    }

    func show() {
        model.stopRecording()
        if !window.isVisible { state.tab = .device }
        state.visible = true
        NSApp.activate()
        window.makeKeyAndOrderFront(nil)
    }

    func windowDidResignKey(_ notification: Notification) {
        if case .djiShortcut = model.recording { model.stopRecording() }
    }

    func windowDidBecomeKey(_ notification: Notification) {
        model.dji.refreshAccess()
    }

    func windowWillClose(_ notification: Notification) {
        state.visible = false
        if !model.dji.enabled { model.dji.stop() }
    }
}

@MainActor @Observable
final class DJIMicWindowState {
    enum Tab: String, CaseIterable { case device = "Device", shortcuts = "Shortcuts", practice = "Practice" }

    var visible = false
    var tab = Tab.device

    let readStatus: (DJIMicSource) -> DJIMicStatus
    let openSettings: (SystemSettingsPane) -> Void
    let test: (DJIMicController) -> Void
    let audio: DJIMicAudio

    init(readStatus: @escaping (DJIMicSource) -> DJIMicStatus = { DJIMicStatus.read($0) },
         openSettings: @escaping (SystemSettingsPane) -> Void = { $0.open() },
         test: @escaping (DJIMicController) -> Void = { $0.startTesting() },
         audio: DJIMicAudio = .shared) {
        self.readStatus = readStatus
        self.openSettings = openSettings
        self.test = test
        self.audio = audio
    }
}

extension Color {
    static var djiDetail: Color { .editorDetail }
}

struct DJIMicView: View {
    static let initialSize = NSSize(width: 514, height: 548)
    let model: ControlCenterModel
    let state: DJIMicWindowState
    private var mic: DJIMicController { model.dji }

    var body: some View {
        VStack(spacing: 0) {
            Picker("DJI settings", selection: Binding(get: { state.tab }, set: { switchTab($0) })) {
                ForEach(DJIMicWindowState.Tab.allCases, id: \.self) { Text($0.rawValue).tag($0) }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .controlSize(.large)
            .frame(maxWidth: 360)
            .padding(.vertical, 16)

            Group {
                switch state.tab {
                case .device:
                    DJIDeviceView(model: model, state: state) { switchTab(.shortcuts) }
                case .shortcuts:
                    DJIMicShortcuts(model: model)
                case .practice:
                    DJIPracticeView(mic: mic, state: state)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            Divider()
            controls.padding(.horizontal, 20).frame(minHeight: 56)
        }
        .frame(minWidth: 468, idealWidth: Self.initialSize.width, maxWidth: 680,
               minHeight: 470, idealHeight: Self.initialSize.height, maxHeight: 700)
        .background(Color(nsColor: .windowBackgroundColor))
    }

    private func switchTab(_ next: DJIMicWindowState.Tab) {
        guard next != state.tab else { return }
        model.stopRecording()
        if mic.enabled && next != .device {
            mic.pauseForPractice()
        } else {
            mic.cancelGestures()
        }
        state.tab = next
    }

    private var controls: some View {
        HStack(spacing: 10) {
            Text(status)
                .font(.callout).foregroundStyle(Color.djiDetail)
                .monospacedDigit()
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityLabel(status)
            Spacer(minLength: 0)
            if mic.listening {
                Button(mic.enabled ? "Stop Listening" : "Stop Test") { mic.stop() }
            }
            if state.tab == .shortcuts {
                Button("Practice") { switchTab(.practice) }
                    .buttonStyle(.borderedProminent)
                    .disabled(model.recording != nil)
            } else if !mic.listening {
                Button(mic.linkFailed ? "Retry Link Test" : "Test Link Button") {
                    switchTab(.practice)
                    state.test(mic)
                }
                .buttonStyle(.borderedProminent)
            } else if state.tab == .practice && mic.needsShortcutAccess {
                Button(SystemSettingsPane.shortcutAccess.title) { state.openSettings(.shortcutAccess) }
                    .buttonStyle(.borderedProminent)
                    .accessibilityLabel("Open \(ShortcutAccess.paneName) for VibeKey")
            } else if !mic.enabled && mic.ready {
                Button("Enable Shortcuts") {
                    mic.enable()
                    if mic.enabled { state.tab = .device }
                }
                .buttonStyle(.borderedProminent)
                .disabled(!mic.canEnable || !mic.shortcutAccess || model.recording != nil)
            }
        }
    }

    private var status: String {
        if mic.enabled { return mic.sentCount == 0 ? "Shortcuts on" : "Shortcuts on · \(mic.sentCount) sent" }
        if model.recording != nil { return "Esc cancels recording" }
        if !mic.listening {
            if state.tab == .practice { return "Preview only · No keys sent" }
            return state.tab == .shortcuts ? "Profiles save on this Mac" : "Shortcuts off"
        }
        if mic.paused { return "Test paused · No keys sent" }
        if !mic.ready { return "Connecting…" }
        if mic.reusingTest && mic.testCount == 0 { return "Link already tested" }
        if mic.testCount == 0 { return "Test mode · No keys sent" }
        return "\(mic.testCount) \(mic.testCount == 1 ? "press" : "presses") · No keys sent"
    }
}
