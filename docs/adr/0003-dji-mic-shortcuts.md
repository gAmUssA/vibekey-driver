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

Require a test tap and explicit enable on each connection. Deliver one keystroke through the same sender as existing keystroke actions. Keep DJI events out of the Ulanzi gesture engine, shell commands, agent actions and device writer.

## Consequences

macOS owns the preferences file format through [UserDefaults](https://developer.apple.com/documentation/foundation/userdefaults). `DJIMicController` reads and writes the strings `djiSource` (a source name) and `djiShortcut` (a canonical keystroke). Unknown or invalid values fall back to Mic Mini USB and Control–Option–Space. No change to `config.json` or preset migration is needed. Stopping, losing the selected connection or quitting releases the input. No launch automatically enables DJI.

Shared USB IDs cannot establish the transmitter model. Bluetooth headset audio can interrupt reports. The [manual checks](../../README.md#dji-hardware-checks) cover these limits and the [protocol notes](../../PROTOCOL.md#dji-mic-button-inputs) distinguish measured data from implementation choices.
