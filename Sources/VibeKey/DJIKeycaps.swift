import SwiftUI
import VibeKeyCore

struct DJIKeycaps: View {
    let text: String

    var body: some View {
        HStack(spacing: 4) {
            if text.isEmpty {
                Text("No Action").foregroundStyle(.secondary)
            } else {
                ForEach(Array(text.split(separator: "+").enumerated()), id: \.offset) { _, part in
                    Text(cap(String(part)))
                        .font(.system(size: 13, weight: .medium, design: .rounded))
                        .frame(minWidth: 13, minHeight: 20)
                        .padding(.horizontal, 4)
                        .background(.primary.opacity(0.055), in: RoundedRectangle(cornerRadius: 5))
                        .overlay(RoundedRectangle(cornerRadius: 5).strokeBorder(.primary.opacity(0.12)))
                }
            }
        }
        .lineLimit(1)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(text.isEmpty ? "No action" : text.replacingOccurrences(of: "+", with: " "))
    }

    private func cap(_ part: String) -> String {
        switch part {
        case "ctrl": "⌃"
        case "option": "⌥"
        case "shift": "⇧"
        case "cmd": "⌘"
        case "return": "↩"
        default: KeyLabel.symbols(part)
        }
    }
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
