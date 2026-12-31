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
        window.styleMask = [.titled, .closable, .miniaturizable]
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
}

struct DJIMicView: View {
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
            .frame(width: 372)
            .padding(.top, 18)
            .padding(.bottom, 6)

            Group {
                switch state.tab {
                case .device:
                    DJIDeviceView(model: model, visible: state.visible) { switchTab(.shortcuts) }
                case .shortcuts:
                    DJIMicShortcuts(model: model)
                case .practice:
                    DJIPracticeView(mic: mic)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            if let message = mic.message {
                Label(message, systemImage: mic.listening && !mic.ready ? "antenna.radiowaves.left.and.right"
                      : "exclamationmark.triangle")
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 20)
                    .padding(.vertical, 9)
            }
            Divider()
            controls.padding(16)
        }
        .frame(width: 514, height: 608)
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
        HStack(spacing: 12) {
            HStack(spacing: 7) {
                Circle().fill(mic.enabled ? Color.green : mic.ready ? Color.accentColor : Color.secondary)
                    .frame(width: 8, height: 8)
                Text(status).lineLimit(2).monospacedDigit()
            }
            .accessibilityElement(children: .combine)
            Spacer(minLength: 0)
            if mic.listening {
                Button(mic.enabled ? "Stop Listening" : "Stop Test") { mic.stop() }
            }

            if state.tab == .shortcuts {
                Button("Practice") { switchTab(.practice) }
                    .buttonStyle(.borderedProminent)
                    .disabled(model.recording != nil)
            } else if !mic.listening {
                Button("Test Link Button") {
                    switchTab(.practice)
                    mic.startTesting()
                }
                .buttonStyle(.borderedProminent)
            } else if !mic.enabled {
                Button("Enable Shortcuts") {
                    mic.enable()
                    if mic.enabled { state.tab = .device }
                }
                .buttonStyle(.borderedProminent)
                .disabled(!mic.canEnable || model.recording != nil)
            }
        }
    }

    private var status: String {
        if mic.enabled { return "Shortcuts on · \(mic.sentCount) sent" }
        if !mic.listening { return state.tab == .practice ? "Preview only" : "Listening off" }
        if !mic.ready { return "Connecting…" }
        if mic.reusingTest && mic.testCount == 0 { return "Already tested" }
        return "Test mode · \(mic.testCount) \(mic.testCount == 1 ? "press" : "presses")"
    }
}
