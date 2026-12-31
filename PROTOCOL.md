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
| host→dev | `01 01 02 01` | Get battery; reply `81 01 02 11 …` ([Battery](#battery)) |
| host→dev | `01 01 42 01` | Get sleep timer; reply `81 01 42 11 10 0e`, little-endian seconds (3,600) |
| host→dev | `06 03 0a 01` | Is the pad awake; reply `06 03 0a 11 01`, or `06 03 0a 11` while it sleeps |
| dev→host | `0b 7b <mV lo> <mV hi> <flags> <percent> …` | Status notice, sent unprompted ([Battery](#battery)) |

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

### Battery

Captured 2026-12-31 in standalone mode, at 80 %, not charging. Field meanings come from the parser in `Ulanzi_Studio.dylib`; both layouts agree with the captures.

| Message | Voltage, mV (little-endian) | Percent | Charging |
|---|---|---|---|
| Reply `81 01 02 11 76 0f 50 00 3f 02` | bytes 4–5 (3,958) | bytes 6–7, little-endian | byte 10 non-zero |
| Notice `0b 7b 77 0f 00 50 43 02` | bytes 2–3 (3,959) | byte 5 | byte 4, bit `08` |

- Charging has not been captured yet. Voltage `ffff` means no reading.
- Reply bytes 8–9 and notice bytes 6–7 rise slowly while the pad is awake; their meaning is unknown.
- Routes: the USB receiver answers `06` requests itself. `01` requests go to the pad, which answers only while awake; asleep, it drops them.
- None of these requests put the device in app mode: controls keep typing their stored keys.

## DJI Mic button inputs

The following observations come from the cited projects. The VibeKey implementation still needs physical confirmation on each receiver and firmware. None of these inputs use the Ulanzi protocol.

### Mic Mini and Mic 3 USB

Match USB vendor `2CA3` and Consumer Control (primary page `0C`, usage `01`). The Mini family uses product `4011`. The Mic 3 family uses `4015`, or `4115` in four-channel mode. [Other receivers share those IDs](https://miccontrol.app/blog/dji-receivers-same-usb-id/), so the ID selects candidates only.

[Mic Mini observations](https://github.com/conchoecia/dji-mic-button/tree/6ed75a34631b824fc75b72968fe173159e19f025#findings) identify report 6 and usage `E9`. A [first-generation receiver](https://github.com/Misakago/dji-vibe-mic/issues/6#issuecomment-8224085715) released after just 1 ms. [dji-vibe-mic](https://github.com/Misakago/dji-vibe-mic/blob/e4f17745f0c67981e78f5be4d13a6c59db6fd8d4/Sources/MenuApp/USB.swift) and its [Mic 3 fork](https://github.com/JosssphZhou/dji-vibe-mic/blob/19999a68efb7a3e627e7ffb2cd94dfa71f75ffc3/Sources/App/Receiver.swift) use the union of volume increment and decrement.

| Consumer page | Usage | Value | Interpretation |
|---|---|---|---|
| `0C` | `E9` or `EA` | `01` | Down while either usage is active |
| `0C` | `E9` or `EA` | `00` | Release when both are clear |

These are IOKit element values. [DJIMicTests](Tests/VibeKeyCoreTests/DJIMicTests.swift) exercises them directly. A complete press shorter than 700 ms counts once. The receiver does not identify the individual transmitter in this event.

### Mic 2 Bluetooth

Use a connected, paired Mic 2 with exactly one standard Serial Port service (UUID `1101`) advertising RFCOMM channel 10. VibeKey opens it for passive reports. It never requests battery state or enters a device test mode.

**Channel lifetime.** In one hardware check, opening the channel during headset audio produced 172 control envelopes in 98 seconds with no 22-byte Link reports. Switching the Mac’s routes after opening did not recover that session. Opening after audio settled produced 57 accepted Link reports in the first 15 seconds. Explicitly closing the channel could interrupt the entire Bluetooth connection. A Link press with the channel left open did not reproduce that drop.

Wait for the transmitter’s Core Audio endpoint, then five seconds of idle audio before opening. These are host checks. The transmitter still decides which physical taps to report. A report timeout on an open channel pauses shortcut delivery. See [connection tests](Tests/VibeKeyCoreTests/DJIMic2GateTests.swift) and [captured status fixtures](Tests/VibeKeyCoreTests/DJIMic2StreamTests.swift).

The [Mic 2 SPP notes](https://github.com/conradwhitmore/DJI-Mic-Bridge/blob/71d5ab88043ef87fb64f71b503ad8e1de511adeb/docs/PROTOCOL.md) and [MicDock status parser](https://github.com/ruanbyte/MicDock/blob/ba0aaaa130745d1bce1ca1b08d2dd720f8ac7990/Sources/MicDeskAudio/MicTwoStatus.swift) describe the following formats. Offsets start at zero.

- `AA 00 N`, then `N` bytes of DUML and `A5`. With `AA 14 N`, five 125-byte blocks precede DUML. Check `55 77 05` at block offsets 6–8 and `00` at 124. Only the second form allows `N = 0`.
- A 58-byte DUML Link status begins `55 3A 04`, includes source `3A` and destination `02` at offsets 4–5, a little-endian sequence at 6–7, and `00 02 FF` at 8–10. Require the rising edge of bit `08` at offset 20. Recording and noise cancellation changes never qualify.
- Check CRC-8 at offset 3 over the first three bytes (initial `77`, reflected polynomial `8C`). Check the final little-endian CRC-16 over all preceding DUML bytes (initial `3692`, reflected polynomial `8408`).
- A first report establishes a baseline. Ignore duplicate or backward sequences, allowing wraparound. Require a new baseline after corruption or a gap over three seconds. Expire incomplete packets after 200 ms. The first fragment dates a tap for the test-to-live boundary.

#### Mic 2 sideband status

The Pocket 3 combo transmitter we tested emitted about four 22-byte reports per second without sending a `02 FF` frame. Two Link presses produced two pulses. A separate press and release supplied the literal status bytes in [DJIMic2StreamTests](Tests/VibeKeyCoreTests/DJIMic2StreamTests.swift).

- When block offset 10 is `10`, offset 11 carries one status byte. Offset 12 counts blocks modulo 256. Discard an incomplete report and require a new baseline on a sequence gap. Skip the voice payload entirely.
- Assemble `55 16 05 ?? 19 00 00 01 77` followed by a CRC-8 at offset 9 covering bytes 10–21. Use the same CRC-8 algorithm as DUML. The Link byte at offset 12 of the assembled report changed from `00` to `01` and back to `00`. Only the first transition counts. Ignore padding between reports.
- Prefer explicit DUML Link reports once observed so the same press cannot fire twice. An open channel or unrelated control packets alone cannot enable shortcuts.

The [DjiMic parser](https://github.com/motaiyun/DjiMic/blob/3e8f3020a08dcef46013b4768c3c3020f4c756b9/Sources/DjiMicCore/DjiSppParser.swift) documents sideband framing. Tests also use its [idle, noise cancellation and recording captures](https://github.com/motaiyun/DjiMic/blob/3e8f3020a08dcef46013b4768c3c3020f4c756b9/Tests/DjiMicCoreTests/DjiMicCoreTests.swift) and a [DUML checksum example](https://github.com/ShadowBitBasher/DJI-Mic-Control/blob/9ba76880807a71d4eaba74c785dbee186a98f43b/PROTOCOL.md). The 58-byte path has only had offline interoperability checks with [MicDock’s synthetic encoder](https://github.com/ruanbyte/MicDock/blob/ba0aaaa130745d1bce1ca1b08d2dd720f8ac7990/Tests/MicDeskAudioTests/MicTwoStatusTests.swift). Keep fixtures free of audio and device identifiers.

Both inputs drop events at least 200 ms old. Immediate and timed modes suppress taps within 400 ms of the last release. Multi-tap profiles with extra assignments use a 180 ms guard and group taps less than 800 ms apart. The third tap completes a group immediately. The timed selector allows 550 ms to prepare, followed by three action windows of 650, 850 or 1,100 ms each. These thresholds and the 700 ms USB hold limit are VibeKey choices. See [ADR 0003](docs/adr/0003-dji-mic-shortcuts.md) and [third-party notices](THIRD_PARTY_NOTICES.txt).
