import SwiftUI
import VibeKeyCore

/// The pad and the DJI editor share a single keyboard legend.
struct ShortcutKeycaps: View {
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
                Text("Unassigned").foregroundStyle(Color.editorDetail)
            } else {
                ForEach(Array(text.split(separator: "+").enumerated()), id: \.offset) { _, part in
                    Text(Self.cap(String(part)))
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
        Self.compact(text)
    }

    static func compact(_ text: String) -> String {
        let parts = text.split(separator: "+").map(String.init)
        guard let last = parts.last else { return "Unassigned" }
        if parts.count == 1 { return cap(last) }
        return parts.dropLast().map(cap).joined() + " " + cap(last)
    }

    private static let symbols = [
        "ctrl": "⌃", "option": "⌥", "shift": "⇧", "cmd": "⌘", "return": "↩", "tab": "⇥",
        "forwarddelete": "⌦", "delete": "⌫", "home": "↖", "end": "↘", "pageup": "⇞", "pagedown": "⇟"
    ]

    private static func cap(_ part: String) -> String { symbols[part] ?? KeyLabel.symbols(part) }
}

extension Color {
    static var editorDetail: Color { Color(nsColor: .labelColor).opacity(0.76) }
}
