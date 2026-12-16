# Ulanzi VibeKey (USB "AU05") — protocol

Reverse-engineered 2026-12-15/16 against firmware reporting `06 02 03 11 41 00 00 16 28 …` and Ulanzi Studio 3.4.16 (SDK `Ulanzi_Studio.dylib` 2.0.55).
How it was found, and how to redo it after a firmware or app update: [docs/reverse-engineering.md](docs/reverse-engineering.md).

## USB identity

- VID `0xFFF1` (unregistered), PID `0x00DD`, product/vendor string `AU05`, USB full speed
- Vendor app: Ulanzi Studio (`/Applications/Ulanzi Studio.app`, process `UlanziDeck`); the VibeKey is driven by its SDK `Contents/Frameworks/Ulanzi_Studio.dylib`, not by the app's `hidapi` Deck code

| Interface | Class | Purpose |
|---|---|---|
| 0, 1 | USB Audio | Microphone, 2 ch, 48 kHz, class-compliant |
| 2 | HID, usage page 0x0C primary | Report 1 consumer, 2 mouse, 3 boot keyboard (`03 <mods> 00 <key>…`) |
| 3 | HID, vendor page `0xFFFC` | Report `0x55`, 63-byte in/out — encrypted vendor protocol |

## Two modes

- **Standalone** (no host app polling): controls type their stored bindings on interface 2 as standard keyboard reports. This is what VibeKey.app listens to.
- **App mode** (Ulanzi Studio polls `06 01 23 00 01` about once a second): controls report only as vendor events on interface 3, and Ulanzi Studio injects keystrokes itself.

## Vendor report encryption

- Every report on interface 3 is `0x55` followed by 63 bytes.
- Plaintext: the message, zero-padded to 64 bytes.
- Cipher: TEA, 32 rounds, delta `0x9E3779B9`, ECB over 8-byte blocks, little-endian 32-bit words, 16-byte key.
- The key is a constant the SDK writes at runtime (zeros in the file); it is in `Sources/VibeKeyCore/VendorProtocol.swift`.
- The report carries the first 63 ciphertext bytes; only the first 7 blocks (56 bytes) can be decrypted.
- An all-zero block encrypts to `38 90 c4 99 a3 60 aa ad` — the repeating tail of every report.

## Message format

`<route> <group> <cmd> <flags> <payload…>`

- Route `0x06`: device requests answered directly. Route `0x01`: requests the device answers on route `0x81`.
- Flags in requests: `0x01` get, `0x04` set. Replies set bit `0x10` (`0x11` get reply, `0x14` set reply, `0x10` ack).
- A set reply echoes the request payload.

### Messages seen

| Direction | Plaintext | Meaning |
|---|---|---|
| host→dev | `06 01 23 00 01` | Heartbeat poll; device echoes it. Puts the device in app mode while it continues. |
| host→dev | `06 02 03 01` | Device info; reply `06 02 03 11 41 00 00 16 28 00 04 06 03 26 09 29 09 10` |
| host→dev | `06 02 81 01` | Serial numbers; reply carries ASCII `C3D33I021U` and `3671128` |
| host→dev | `01 06 50 04 <slot> 01 <n> (<kind> <code>)×n` | **Set binding** for a control (below) |
| dev→host | `81 06 50 14 <same payload>` | Set-binding acknowledgement |
| host→dev | `01 0b 89 04` | Commit; reply `81 0b 89 10` |
| host→dev | `01 0b 88 01` | Get a binding table; reply `81 0b 88 11 00 00 02 02 02 0a …` (not decoded) |
| dev→host | `8b 10 <id> <state> <slot>` | Control event in app mode; state `01` press, `00` release |
| dev→host | `0b 7b <counter> 0f 00 5a <x> 02` | Periodic status; `0x5a` is likely battery 90 % |

### Controls

| Slot | Control | Event id | Factory binding |
|---|---|---|---|
| 0 | mic | `0x6f` | Ctrl+Option+Space |
| 1 | check | `0x70` | Return |
| 2 | X | `0x71` | Escape |
| 3 | dial click | — | F15 / Pause `0x48` |
| 4 | dial right | `0x72` | F14 / Scroll Lock `0x47` |
| 5 | dial left | `0x73` | F13 / PrintScreen `0x46` |

Factory bindings are as found on the test device, which had been configured once in Ulanzi Studio.

### Binding entries

- Kind `0x02`: HID keyboard usage (one per binding).
- Kind `0x03`: one HID modifier bit — ctrl `0x01`, shift `0x02`, option `0x04`, cmd `0x08`.
- Entries are modifiers first, then the key, e.g. mic = `03 01 03 04 02 2c`.

Ulanzi Studio's key picker maps F13–F17 onto the PC block: F13 `0x46`, F14 `0x47`, F15 `0x48`, F16 `0x49` (Insert), F17 `0x4a` (**Home**).
Real HID F13–F24 are `0x68`–`0x73`; `VibeKey --bind` writes those.
