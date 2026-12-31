# 3. Use DJI Link taps for a dictation shortcut

Status: accepted

Date: 2026-12-30

## Context

The Mini and Mic 3 receivers expose Link taps as USB volume controls. The Mic 2 transmitter in the Osmo Pocket 3 Creator Combo can report Link over Bluetooth. The existing dictation app already owns audio capture and a global toggle shortcut.

We considered three alternatives.

- A global volume-key hook would also see unrelated keyboards and headsets.
- A virtual microphone would introduce a driver and an audio pipeline for a feature that needs only a button.
- A transmitter key-test mode would require device commands and firmware-specific cleanup.

## Decision

Listen to one explicitly selected DJI source. Open only a matching USB Consumer Control collection exclusively so the same button cannot change system volume. For Bluetooth, use a paired Mic 2 and the serial service it advertises. Read status reports and skip audio. Leave [ADR 0001](0001-listen-only-hid.md) unchanged for the Ulanzi pad.

Require a tested shortcut and explicit enable on each connection. Deliver one keystroke per recognized gesture through the same sender as existing keystroke actions. Keep DJI events out of the Ulanzi gesture engine, shell commands, agent actions and device writer.

The mic reports a Link pulse. VibeKey counts single, double and triple taps on the Mac. A profile with only a single-tap shortcut sends it immediately. Other profiles wait for a complete gesture. Pending taps expire on stop, disconnect, sleep or a profile change. The illustrations are the original rest and pressed views from [dji-vibe-mic](https://github.com/Misakago/dji-vibe-mic/tree/4537889d22152d6c483829a0cc1f33cc8594733f/Resources/Practice), distributed with [its license](../../THIRD_PARTY_NOTICES.txt).

## Consequences

macOS manages the app’s [UserDefaults](https://developer.apple.com/documentation/foundation/userdefaults). The selected source remains in `djiSource`, with Mic Mini USB as the fallback. Listening and shortcut authorization last for one connection. No launch automatically enables DJI. Ulanzi presets and `config.json` are independent.

`DJIMicPreferences` owns one property list per source at `djiProfiles.v1.<source>`. Only the editor writes it. The controller reads it at launch and on microphone selection. Each record has `schema_version` 1, a zero-based `selected` index and a nonempty `items` array. Each item has a unique case-insensitive `name` and canonical `single`, `double` and `triple` shortcut strings. The last two can be empty. Missing, invalid or unknown records use the original `djiShortcut` or Control–Option–Space. On the first edit, copy that original shortcut to the other mics before updating `djiShortcut` for older builds.

Shared USB IDs cannot establish the transmitter model. Bluetooth headset audio can interrupt reports. The [manual checks](../../README.md#dji-hardware-checks) cover these limits and the [protocol notes](../../PROTOCOL.md#dji-mic-button-inputs) distinguish measured data from implementation choices.
