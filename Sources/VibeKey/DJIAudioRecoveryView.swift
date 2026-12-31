import SwiftUI

struct DJIAudioRecoveryView: View {
    let state: DJIMicWindowState
    let message: String
    private var audio: DJIMicAudio { state.audio }

    struct Row {
        let label: String
        let name: String
    }

    static func rows(_ changes: [DJIAudioChange]) -> [Row] {
        let output = changes.first { $0.role == .output }?.destination
        let shared = output != nil && changes.first { $0.role == .alerts }?.destination == output
        return [DJIAudioRoute.input, .output, .alerts].compactMap { role in
            guard let change = changes.first(where: { $0.role == role }) else { return nil }
            if shared && role == .alerts { return nil }
            let label = shared && role == .output ? "Output and alerts" : role.rawValue
            return Row(label: label, name: change.destination.name)
        }
    }

    var body: some View {
        VStack(spacing: 8) {
            if let offer = audio.offer {
                Text("Restore Mac audio to use Link").font(.headline)
                ForEach(Self.rows(offer), id: \.label) { row in
                    HStack(spacing: 12) {
                        Text(row.label).foregroundStyle(Color.djiDetail)
                        Spacer(minLength: 4)
                        Text(row.name)
                            .lineLimit(1).truncationMode(.middle)
                            .help(row.name)
                    }
                    .font(.callout)
                    .accessibilityElement(children: .combine)
                }
            } else {
                Text(message).fixedSize(horizontal: false, vertical: true)
            }
            if let problem = audio.problem {
                Text(problem).font(.callout).fixedSize(horizontal: false, vertical: true)
            }
            HStack {
                Button("Sound Settings…") { state.openSettings(.sound) }
                if let offer = audio.offer {
                    Button("Restore Audio") { audio.restore(offer) }
                        .buttonStyle(.borderedProminent)
                        .help("Switch only the Mic 2 routes listed above")
                }
            }
        }
        .frame(maxWidth: .infinity)
    }
}
