import Foundation
import VibeKeyCore

extension ControlCenterModel {
    func padBinding(_ control: DeviceControl) -> DeviceBinding? {
        padOverrides[control] ?? bindings[control]
    }

    func write(_ control: DeviceControl) {
        guard canWrite else { return }
        let text = draft(for: control)
        let binding: DeviceBinding
        do {
            binding = try DeviceBinding(parse: text)
        } catch {
            writeStates[control] = .failed("\(error)")
            return
        }
        writeStates[control] = .writing
        // DeviceWriter waits for acknowledgements on its own thread's run loop.
        Thread { [weak self] in
            let result: Result<Void, Error> = Result { _ = try DeviceWriter().bind(control, to: binding) }
            DispatchQueue.main.async {
                MainActor.assumeIsolated { self?.finishWrite(control, binding: binding, text: text, result: result) }
            }
        }.start()
    }

    func finishWrite(_ control: DeviceControl, binding: DeviceBinding, text: String, result: Result<Void, Error>) {
        switch result {
        case let .failure(error):
            writeStates[control] = .failed("\(error)")
        case .success:
            drafts[control] = nil
            if connected {
                padOverrides[control] = bindings[control] == binding ? nil : binding
            }
            let message = "The pad now sends \(KeyLabel.symbols(text))."
            writeStates[control] = .done(message)
            if syncConfig { saveBinding(binding, for: control, message: message) }
        }
    }

    /// Catch up with an acknowledged write. No second device write is needed.
    func syncToMac(_ control: DeviceControl) {
        guard let binding = padOverrides[control], let text = binding.text,
              !busy, recording == nil, draft(for: control) == text else { return }
        saveBinding(binding, for: control, message: "Mac actions now use \(KeyLabel.symbols(text)).")
    }

    private func saveBinding(_ binding: DeviceBinding, for control: DeviceControl, message: String) {
        do {
            try updateConfig(control, to: binding)
            writeStates[control] = .done(message)
        } catch {
            writeStates[control] = .failed("The pad changed, but config.json couldn’t be updated. \(error)")
        }
    }
}
