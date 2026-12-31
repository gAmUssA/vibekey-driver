import SwiftUI
import VibeKeyCore

/// Display on the active space without activating VibeKey or taking focus from the dictation target.
@MainActor
final class DJISelectorPanel {
    private let panel: NSPanel
    private let content = NSHostingView(rootView: DJISelectorHUD())

    var visible: Bool { panel.isVisible && panel.occlusionState.contains(.visible) && !panel.isKeyWindow }

    init() {
        panel = NSPanel(contentRect: NSRect(x: 0, y: 0, width: 452, height: 146),
                        styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: true)
        panel.contentView = content
        panel.backgroundColor = .clear
        panel.isOpaque = false
        panel.isReleasedWhenClosed = false
        panel.hidesOnDeactivate = false
        panel.ignoresMouseEvents = true
        panel.level = .floating
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]
        panel.isExcludedFromWindowsMenu = true
    }

    func present(_ profile: DJIMicProfile, phase: DJISelector.Phase?, until end: TimeInterval? = nil) {
        guard let phase, phase != .expired else {
            panel.orderOut(nil)
            return
        }
        content.rootView = DJISelectorHUD(profile: profile, phase: phase, beatEnd: end)
        if !panel.isVisible, let screen = NSScreen.main ?? NSScreen.screens.first {
            let frame = screen.visibleFrame
            panel.setFrameOrigin(NSPoint(x: (frame.midX - panel.frame.width / 2).rounded(), y: frame.minY + 74))
            panel.orderFrontRegardless()
        }
        if case let .highlight(action) = phase, NSWorkspace.shared.isVoiceOverEnabled {
            let priority = NSAccessibilityPriorityLevel.high.rawValue
            NSAccessibility.post(element: panel, notification: .announcementRequested,
                                 userInfo: [.announcement: action.title, .priority: priority])
        }
    }
}

private struct DJISelectorHUD: View {
    var profile: DJIMicProfile?
    var phase: DJISelector.Phase?
    var beatEnd: TimeInterval?

    private var instruction: String {
        if case let .highlight(action) = phase, let index = profile?.actions.firstIndex(of: action) {
            return "Beat \(index + 1) · Press Link for \(action.title) · Wait to cancel"
        }
        return "Get ready…"
    }

    var body: some View {
        VStack(spacing: 10) {
            if let profile {
                DJIActionStrip(profile: profile, phase: phase, beatEnd: beatEnd)
                Text(instruction)
                    .font(.callout)
                    .foregroundStyle(Color.djiDetail)
            }
        }
        .padding(12)
        .frame(width: 452, height: 146)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 20))
        .overlay(RoundedRectangle(cornerRadius: 20).strokeBorder(.primary.opacity(0.12)))
    }
}
