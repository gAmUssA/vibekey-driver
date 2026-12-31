import SwiftUI
import VibeKeyCore

extension DJIMicSource {
    private var artworkName: String {
        switch self {
        case .miniUSB: "Mini"
        case .mic2Bluetooth: "Mic2"
        case .mic3USB: "Mic3"
        }
    }

    /// Link button center and height in the original 800 × 640 Practice illustrations.
    fileprivate var link: (center: CGPoint, height: CGFloat) {
        switch self {
        case .miniUSB: (CGPoint(x: 209, y: 304), 120)
        case .mic2Bluetooth: (CGPoint(x: 519, y: 274), 64)
        case .mic3USB: (CGPoint(x: 574, y: 467), 79)
        }
    }

    func artwork(pressed: Bool) -> NSImage? {
        let file = "\(artworkName)-\(pressed ? "Down" : "Rest").png"
        if let url = Bundle.main.url(forResource: file, withExtension: nil, subdirectory: "DJI") {
            return NSImage(contentsOf: url)
        }
        #if DEBUG
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent()
        return NSImage(contentsOf: root.appending(path: "assets/dji/\(file)"))
        #else
        return nil
        #endif
    }
}

struct DJIMicArtwork: View {
    let mic: DJIMicController
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var pressed = false
    @State private var hovering = false
    @State private var pulse: Int?
    @FocusState private var focused: Bool

    var body: some View {
        Button(action: mic.previewTap) {
            GeometryReader { proxy in
                let scale = proxy.size.width / 800
                let link = mic.source.link
                if let image = mic.source.artwork(pressed: pressed && !reduceMotion) {
                    Image(nsImage: image).resizable().scaledToFit()
                        .accessibilityHidden(true)
                    if hovering || focused || pressed || (mic.ready && mic.testCount == 0) {
                        let left = mic.source == .miniUSB
                        let center = CGPoint(x: link.center.x * scale, y: link.center.y * scale)
                        Capsule()
                            .fill(Color.accentColor.opacity(pressed ? 0.45 : 0.06))
                            .strokeBorder(Color.accentColor, lineWidth: 2)
                            .frame(width: 23, height: link.height * scale + 9)
                            .position(center)
                        Rectangle().fill(Color.accentColor)
                            .frame(width: 23, height: 1.5)
                            .position(x: center.x + (left ? -22 : 22), y: center.y)
                        Text("Link").font(.callout.weight(.semibold))
                            .position(x: center.x + (left ? -51 : 51), y: center.y)
                    }
                } else {
                    Image(systemName: "mic").font(.largeTitle)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }
            .aspectRatio(800.0 / 640, contentMode: .fit)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .focused($focused)
        .overlay {
            if focused { RoundedRectangle(cornerRadius: 10).strokeBorder(Color.accentColor, lineWidth: 2) }
        }
        .disabled(!mic.canPreview)
        .onHover { hovering = $0 }
        .help("Simulate one Link press without sending a shortcut")
        .accessibilityLabel("Simulate a Link press on DJI \(mic.source.modelName)")
        .accessibilityHint("Practice sends no shortcuts")
        .onChange(of: mic.tapPulse) { _, value in pulse = value }
        .task(id: pulse) {
            guard pulse != nil else { return }
            pressed = true
            try? await Task.sleep(for: .milliseconds(170))
            if !Task.isCancelled { pressed = false }
        }
    }
}
