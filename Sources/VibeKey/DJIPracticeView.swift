import SwiftUI
import VibeKeyCore

struct DJIPracticeView: View {
    let mic: DJIMicController
    let state: DJIMicWindowState
    private var profile: DJIMicProfile { mic.profile }
    private var gesture: DJIRecognizer { mic.gesture }

    var body: some View {
        VStack(spacing: 12) {
            Spacer(minLength: 0)
            DJIMicArtwork(mic: mic)
                .frame(maxWidth: 302, maxHeight: 216)
                .layoutPriority(-1)
            VStack(spacing: 3) {
                Text("DJI \(mic.source.modelName)").font(.title3.weight(.semibold))
                Text("\(profile.name) · \(profile.mode.title)")
                    .font(.callout).foregroundStyle(Color.djiDetail).lineLimit(1)
                    .help(profile.name)
            }
            DJIActionStrip(profile: profile, phase: gesture.phase, result: gesture.result,
                           expectsStop: mic.showingPreview && gesture.expectsStop, beatEnd: gesture.beatEnd)
            feedback
                .multilineTextAlignment(.center)
                .frame(minHeight: 50)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 22)
        .padding(.bottom, 12)
    }

    @ViewBuilder private var feedback: some View {
        if mic.paused, let message = mic.message {
            DJIAudioRecoveryView(state: state, message: message)
        } else if mic.source == .mic2Bluetooth && !mic.listening && !mic.showingPreview && state.audio.routed {
            DJIAudioRecoveryView(state: state, message: "Choose a different input, output and alert device.")
        } else if mic.needsShortcutAccess {
            VStack(spacing: 6) {
                Text("Link button verified").font(.headline)
                Text(ShortcutAccess.guidance)
                Text(ShortcutAccess.staleEntryHelp).font(.callout).foregroundStyle(Color.djiDetail)
            }
            .fixedSize(horizontal: false, vertical: true)
        } else if let message = mic.message, !mic.showingPreview || !mic.linkFailed {
            VStack(spacing: 6) {
                if mic.linkFailed {
                    Label("Link unavailable", systemImage: "exclamationmark.triangle").font(.headline)
                } else if !mic.ready && mic.listening {
                    ProgressView().controlSize(.small)
                }
                Text(message).fixedSize(horizontal: false, vertical: true)
                if mic.recoveryPane == .shortcutAccess {
                    Text(ShortcutAccess.staleEntryHelp).font(.callout).foregroundStyle(Color.djiDetail)
                        .fixedSize(horizontal: false, vertical: true)
                }
                if let pane = mic.recoveryPane {
                    Button(pane.title) { state.openSettings(pane) }
                }
            }
        } else {
            VStack(spacing: 5) {
                Text(instruction).font(.headline)
                Text(hint).font(.callout).foregroundStyle(Color.djiDetail)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.updatesFrequently)
        }
    }

    private var instruction: String {
        let press = mic.showingPreview ? "Click" : "Press Link"
        if gesture.phase == .preparing { return "Watch for the highlight" }
        if case let .highlight(action) = gesture.phase { return "\(press) for \(action.title)" }
        if gesture.cancelled { return "Selection cancelled" }
        if gesture.pendingTaps > 0 { return gesture.pendingTaps == 1 ? "One tap" : "Two taps" }
        if gesture.expectsStop && mic.showingPreview { return "Click again to stop" }
        if mic.canEnable && !mic.showingPreview && profile.mode == .dictationOnly { return "Link button verified" }
        if let result = gesture.result {
            let source = mic.showingPreview ? "Preview" : "Transmitter"
            if profile[result].isEmpty { return "No shortcut for \(result.title.lowercased())" }
            return "\(source) · \(profile.title(for: result))"
        }
        if mic.canEnable { return "Press Link to test again" }
        return mic.ready ? "Press Link on the transmitter" : "Click the mic to practice"
    }

    private var hint: String {
        if gesture.phase == .preparing { return "Choose the action while it’s highlighted." }
        if case let .highlight(action) = gesture.phase, let index = profile.actions.firstIndex(of: action) {
            return "Beat \(index + 1) of \(profile.actions.count) · Wait to cancel"
        }
        if gesture.pending { return "Tap again within 0.8 seconds or wait." }
        if mic.canEnable { return "Enable shortcuts to use \(profile.name) in other apps." }
        if mic.showingPreview && mic.ready { return "Use the transmitter to verify the physical button." }
        if mic.source == .mic2Bluetooth && mic.ready && mic.testCount == 0 {
            return "Press and release deliberately. Mic 2 can miss very quick taps."
        }
        if let result = gesture.result, profile[result].isEmpty { return "Assign one in Shortcuts." }
        if gesture.expectsStop { return "This preview leaves your dictation app alone." }
        switch profile.mode {
        case .dictationOnly:
            return "One press starts dictation. The next stops it."
        case .multiTap:
            return profile.hasMultipleTaps
                ? "Tap about half a second apart."
                : "Only single tap has a shortcut. Add more in Shortcuts."
        case .timedSelector:
            return "Choose an action with a second press, or wait to cancel."
        }
    }
}

/// Keep actions in the same positions in Practice and over the target app.
struct DJIActionStrip: View {
    let profile: DJIMicProfile
    let phase: DJISelector.Phase?
    var result: DJIAction?
    var expectsStop = false
    var beatEnd: TimeInterval?

    private var tint: Color { profile.mode == .timedSelector ? profile.selector.tint.color : .accentColor }
    private var single: Bool { profile.mode == .dictationOnly }

    var body: some View {
        HStack(spacing: 6) {
            ForEach(profile.actions, id: \.self) { action in
                let active = phase == .highlight(action) || (phase == nil && action == result)
                let stop = expectsStop && action == .single
                let layout = single ? AnyLayout(HStackLayout(spacing: 12)) : AnyLayout(VStackLayout(spacing: 7))
                layout {
                    Image(systemName: stop ? "stop.fill" : action.symbol(in: profile.mode))
                        .font(.system(size: 15, weight: .medium))
                        .foregroundStyle(Color.djiDetail)
                        .frame(height: 17)
                        .accessibilityHidden(true)
                    Text(stop ? "Stop dictation" : profile.title(for: action))
                        .fontWeight(active ? .bold : .medium)
                    ShortcutKeycaps(text: profile[action])
                }
                .frame(maxWidth: single ? nil : .infinity)
                .padding(.vertical, single ? 10 : 11)
                .padding(.horizontal, single ? 18 : 5)
                .background(active ? tint.opacity(0.12) : .clear, in: RoundedRectangle(cornerRadius: 10))
                .overlay {
                    if active {
                        RoundedRectangle(cornerRadius: 10).strokeBorder(tint, lineWidth: 2)
                    }
                }
                .overlay(alignment: .bottom) {
                    if active, phase != nil, let beatEnd {
                        DJIBeatProgress(tint: tint, end: beatEnd, length: profile.selector.pace.seconds)
                            .padding(.horizontal, 14)
                            .padding(.bottom, 4)
                    }
                }
                .accessibilityElement(children: .combine)
                .accessibilityAddTraits(active ? [.isSelected] : [])
                .accessibilityHidden(expectsStop && !stop)
            }
        }
    }
}

private struct DJIBeatProgress: View {
    let tint: Color
    let end: TimeInterval
    let length: TimeInterval
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        if !reduceMotion {
            TimelineView(.animation(minimumInterval: 1.0 / 24)) { _ in
                let remaining = (end - ProcessInfo.processInfo.systemUptime) / length
                Capsule().fill(tint)
                    .scaleEffect(x: min(1, max(0, remaining)), anchor: .leading)
            }
            .frame(height: 3)
            .accessibilityHidden(true)
        }
    }
}
