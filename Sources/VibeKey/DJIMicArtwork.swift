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

    var body: some View {
        Button(action: mic.previewTap) {
            GeometryReader { proxy in
                let scale = proxy.size.width / 800
                let link = mic.source.link
                if let image = mic.source.artwork(pressed: pressed && !reduceMotion) {
                    Image(nsImage: image).resizable().scaledToFit()
                        .accessibilityHidden(true)
                    Capsule()
                        .fill(Color.accentColor.opacity(pressed ? 0.45 : 0.05))
                        .strokeBorder(Color.accentColor, lineWidth: 2)
                        .frame(width: 23, height: link.height * scale + 9)
                        .position(x: link.center.x * scale, y: link.center.y * scale)
                        .opacity(hovering || pressed ? 1 : 0)
                } else {
                    Image(systemName: "mic").font(.largeTitle)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }
            .aspectRatio(800.0 / 640, contentMode: .fit)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(!mic.canPreview)
        .onHover { hovering = $0 }
        .help("Simulate one Link press without sending a shortcut")
        .accessibilityLabel("Simulate a Link press on DJI \(mic.source.modelName)")
        .accessibilityHint("Practice sends no shortcuts")
        .task(id: mic.tapPulse) {
            guard mic.tapPulse > 0 else { return }
            pressed = true
            try? await Task.sleep(for: .milliseconds(170))
            if !Task.isCancelled { pressed = false }
        }
    }
}
