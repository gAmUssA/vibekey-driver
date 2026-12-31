import SwiftUI
import VibeKeyCore

struct DJIPracticeView: View {
    let mic: DJIMicController
    private var profile: DJIMicProfile { mic.profile }
    private var gesture: DJIRecognizer { mic.gesture }

    var body: some View {
        VStack(spacing: 12) {
            Spacer(minLength: 0)
            DJIMicArtwork(mic: mic)
                .frame(maxWidth: 296, maxHeight: 237)
            VStack(spacing: 4) {
                Text("DJI \(mic.source.modelName)").font(.title3.weight(.semibold))
                Text("\(profile.name) · \(profile.mode.title)")
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            DJIActionStrip(profile: profile, phase: gesture.phase, result: gesture.result,
                           expectsStop: gesture.expectsStop, beatEnd: gesture.beatEnd)
                .padding(.vertical, 4)
            VStack(spacing: 5) {
                Text(feedback).font(.headline).accessibilityAddTraits(.updatesFrequently)
                Text(hint).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .multilineTextAlignment(.center)
            .frame(minHeight: 55)
            Spacer(minLength: 0)
            Label("Practice never sends keys.", systemImage: "keyboard")
                .font(.callout).foregroundStyle(.secondary)
        }
        .padding(.horizontal, 24)
        .padding(.vertical, 14)
    }

    private var feedback: String {
        let input = mic.showingPreview ? "Preview" : "Link"
        if gesture.phase == .preparing { return "Get ready…" }
        if case let .highlight(action) = gesture.phase { return "Press again for \(action.title)" }
        if gesture.cancelled { return "Selection cancelled" }
        if gesture.pendingTaps > 0 { return gesture.pendingTaps == 1 ? "One tap…" : "Two taps…" }
        if let result = gesture.result {
            let value = profile[result]
            let keys = value.isEmpty ? "No action" : KeyLabel.symbols(value)
            return "\(input) · \(profile.title(for: result)) → \(keys)"
        }
        if mic.canEnable { return "Link verified" }
        return mic.ready ? "Press Link on the transmitter" : "Click the microphone to practice"
    }

    private var hint: String {
        if gesture.phase == .preparing { return "Press again when your action lights up." }
        if case let .highlight(action) = gesture.phase, let index = profile.actions.firstIndex(of: action) {
            return "Beat \(index + 1) of \(profile.actions.count) · Wait to cancel."
        }
        if gesture.expectsStop {
            return mic.showingPreview ? "Click to stop practice dictation." : "Press Link to stop practice dictation."
        }
        if gesture.pending { return "Tap again within 0.8 seconds or wait." }
        if mic.canEnable { return "Enable shortcuts when you’re ready to use them in other apps." }
        if mic.showingPreview && mic.ready { return "Now use the physical Link button to verify your mic." }
        switch profile.mode {
        case .dictationOnly:
            return "One press starts dictation. The next stops it."
        case .multiTap:
            return profile.hasMultipleTaps
                ? "Try one, two or three taps about half a second apart."
                : "Only single tap is assigned. Add more in Shortcuts."
        case .timedSelector:
            return "Press once to start, then again as your action lights up."
        }
    }
}

/// Practice and the floating selector share the same layout, order, keycaps and highlight.
struct DJIActionStrip: View {
    let profile: DJIMicProfile
    let phase: DJISelector.Phase?
    var result: DJIAction?
    var expectsStop = false
    var beatEnd: TimeInterval?

    private var tint: Color { profile.mode == .timedSelector ? profile.selector.tint.color : .accentColor }

    var body: some View {
        HStack(spacing: 8) {
            ForEach(profile.actions, id: \.self) { action in
                let active = phase == .highlight(action) || (phase == nil && action == result)
                let stop = expectsStop && action == .single
                let title = stop ? "Press to stop" : profile.title(for: action)
                VStack(spacing: 7) {
                    Image(systemName: stop ? "stop.fill" : action.symbol(in: profile.mode))
                        .font(.system(size: 16, weight: .medium))
                        .foregroundStyle(active ? tint : .secondary)
                        .frame(height: 18)
                        .accessibilityHidden(true)
                    Text(title).fontWeight(.semibold)
                    DJIKeycaps(text: profile[action])
                        .scaleToFitWidth()
                }
                .frame(maxWidth: profile.actions.count == 1 ? 190 : .infinity)
                .padding(.vertical, 12)
                .padding(.horizontal, 5)
                .background(active ? tint.opacity(0.12) : Color.primary.opacity(0.035),
                            in: RoundedRectangle(cornerRadius: 13))
                .overlay {
                    RoundedRectangle(cornerRadius: 13)
                        .strokeBorder(active ? tint : Color.secondary.opacity(0.12), lineWidth: active ? 2 : 1)
                }
                .overlay(alignment: .bottom) {
                    if active, phase != nil, let beatEnd {
                        DJIBeatProgress(tint: tint, end: beatEnd, length: profile.selector.pace.seconds)
                            .padding(.horizontal, 14)
                            .padding(.bottom, 5)
                    }
                }
                .opacity(expectsStop && !stop ? 0.45 : 1)
                .accessibilityElement(children: .combine)
                .accessibilityAddTraits(active ? [.isSelected] : [])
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

private extension DJIKeycaps {
    func scaleToFitWidth() -> some View {
        ViewThatFits(in: .horizontal) {
            fixedSize()
            Text(KeyLabel.symbols(text)).lineLimit(1).minimumScaleFactor(0.65)
        }
        .frame(height: 21)
    }
}
