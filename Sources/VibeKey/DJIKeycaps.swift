import SwiftUI
import VibeKeyCore

struct DJIKeycaps: View {
    let text: String
    var large = false

    var body: some View {
        ViewThatFits(in: .horizontal) {
            caps.fixedSize()
            Text(compactLabel)
                .font(.system(.callout, design: .monospaced))
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
        .frame(height: large ? 44 : 24)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(text.isEmpty ? "No action" : text.replacingOccurrences(of: "+", with: " "))
    }

    private var caps: some View {
        HStack(spacing: 4) {
            if text.isEmpty {
                Text("Unassigned").foregroundStyle(Color.djiDetail)
            } else {
                ForEach(Array(text.split(separator: "+").enumerated()), id: \.offset) { _, part in
                    Text(cap(String(part)))
                        .font(.system(large ? .title2 : .body, design: .monospaced, weight: .medium))
                        .foregroundStyle(.primary)
                        .frame(minWidth: large ? 22 : 13, minHeight: large ? 40 : 23)
                        .padding(.horizontal, large ? 10 : 5)
                        .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 5))
                        .overlay(RoundedRectangle(cornerRadius: 5).strokeBorder(.primary.opacity(0.20)))
                }
            }
        }
        .lineLimit(1)
    }

    private var compactLabel: String {
        let parts = text.split(separator: "+").map(String.init)
        guard let last = parts.last else { return "Unassigned" }
        return parts.dropLast().map(cap).joined() + " " + cap(last)
    }

    private static let symbols = [
        "ctrl": "⌃", "option": "⌥", "shift": "⇧", "cmd": "⌘", "return": "↩", "tab": "⇥",
        "forwarddelete": "⌦", "delete": "⌫", "home": "↖", "end": "↘", "pageup": "⇞", "pagedown": "⇟"
    ]

    private func cap(_ part: String) -> String { Self.symbols[part] ?? KeyLabel.symbols(part) }
}

extension DJISelectorTint {
    var color: Color {
        switch self {
        case .system: .accentColor
        case .green: .green
        case .orange: .orange
        case .purple: .purple
        case .pink: .pink
        }
    }
}

extension DJIAction {
    func symbol(in mode: DJIMicMode) -> String {
        switch self {
        case .single: mode == .multiTap ? "1.circle" : "mic.fill"
        case .double: "2.circle"
        case .triple: "3.circle"
        case .send: "paperplane.fill"
        case .undo: "arrow.uturn.backward"
        }
    }
}
