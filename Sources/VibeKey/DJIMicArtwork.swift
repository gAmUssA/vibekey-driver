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
    let model: ControlCenterModel
    private var mic: DJIMicController { model.dji }
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var pressed = false
    @State private var choosingGesture = false

    var body: some View {
        GeometryReader { proxy in
            let scale = proxy.size.width / 800
            let link = mic.source.link
            ZStack(alignment: .topLeading) {
                if let image = mic.source.artwork(pressed: pressed && !reduceMotion) {
                    Image(nsImage: image).resizable().scaledToFit()
                        .accessibilityHidden(true)
                    linkMenu(height: link.height * scale + 9)
                        .position(x: link.center.x * scale + (mic.source == .miniUSB ? -34 : 34),
                                  y: link.center.y * scale)
                } else {
                    Image(systemName: "mic").font(.largeTitle)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }
        }
        .aspectRatio(800.0 / 640, contentMode: .fit)
        .task(id: mic.tapPulse) {
            guard mic.tapPulse > 0, mic.listening else { return }
            pressed = true
            try? await Task.sleep(for: .milliseconds(180))
            if !Task.isCancelled { pressed = false }
        }
    }

    private func linkMenu(height: CGFloat) -> some View {
        Button { choosingGesture = true } label: {
            HStack(spacing: 0) {
                if mic.source == .miniUSB { tag; connector }
                Capsule()
                    .fill(Color.accentColor.opacity(pressed ? 0.6 : 0.08))
                    .strokeBorder(pressed ? Color.white : Color.accentColor, lineWidth: 2)
                    .frame(width: 25, height: height)
                if mic.source != .miniUSB { connector; tag }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(mic.listening)
        .accessibilityLabel("Edit Link button shortcuts")
        .help("Choose a Link gesture to record its shortcut")
        .popover(isPresented: $choosingGesture) {
            VStack(alignment: .leading) {
                Text("Record a shortcut").font(.headline)
                ForEach(DJITapGesture.allCases, id: \.self) { gesture in
                    Button(gesture.title) {
                        choosingGesture = false
                        model.startRecording(.djiShortcut(gesture))
                    }
                }
            }
            .padding()
        }
    }

    private var tag: some View {
        Text("Link").font(.callout.weight(.semibold))
            .frame(width: 50, height: 24)
            .foregroundStyle(.white)
            .background(pressed ? Color.green : Color.accentColor, in: Capsule())
    }

    private var connector: some View {
        Rectangle().fill(Color.accentColor).frame(width: 18, height: 2)
    }
}
