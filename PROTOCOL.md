# Ulanzi VibeKey (USB "AU05") — observed protocol

Captured 2026-12-15 with `tools/sniff.swift` (read-only; nothing sent to the device).

## USB identity

- VID `0xFFF1` (unregistered), PID `0x00DD`, product/vendor string `AU05`, USB 1.1 full speed
- Vendor app: Ulanzi Studio (`/Applications/Ulanzi Studio.app`, process `UlanziDeck`), Qt + hidapi + OpenSSL + Countly analytics

| Interface | Class | Purpose |
|---|---|---|
| 0, 1 | USB Audio (control + streaming) | Microphone, 2 ch, 48 kHz — class-compliant, macOS driver |
| 2 | HID, usage page 0x0C primary | Report 1 consumer (16-bit usage), 2 mouse (5 buttons, X/Y, wheel, pan), 3 boot keyboard (mods, reserved, 6 keys; LED output) |
| 3 | HID, vendor page `0xFFFC` | Report `0x55`, 63-byte in/out — Ulanzi Studio control channel |

## Standalone mode (Ulanzi Studio not running)

The device types standard keys on interface 2, report 3 (`03 <mods> 00 <key> …`):

| Control | Report | Meaning |
|---|---|---|
| Dial spin (either direction) | key `0x01`, ~5 ms tap per detent | HID ErrorRollOver — effectively unassigned; direction not distinguishable |
| Dial click | key `0x01`, held ~130 ms | same usage as spin; only press duration differs |
| Mic button | mods `0x01`→`0x05` + key `0x2C` | Left Ctrl + Left Option + Space |
| Check button | key `0x28` | Return |
| X button | key `0x29` | Escape |

The vendor interface still emits one message about every 10 s: `55 eb 64 d0 50 43 bb 76 18 …`.

## App mode (Ulanzi Studio running)

- Ulanzi Studio polls the vendor interface (~1 output report/s); the device answers with `55 24 56 9e f2 28 e1 45 a1 …`.
- Buttons then report only on the vendor interface; Ulanzi Studio injects the keystrokes itself.
- Payload after the `0x55` byte looks like an 8-byte block cipher in ECB mode: an all-zero block encrypts to `38 90 c4 99 a3 60 aa ad`, and one event changes a whole block.
- Identical events give identical ciphertext, so input can be decoded with a lookup table without the key.
- Dial rotation produced two distinct blocks (`9d 70 d0 19 68 0b 19 dc` and `2f 12 54 6e 77 9b b7 de`) — i.e. direction IS available in app mode.
- Capture in app mode was unlabelled; per-control mapping still to be confirmed.
