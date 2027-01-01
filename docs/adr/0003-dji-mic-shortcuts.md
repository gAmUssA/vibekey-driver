# 3. Use DJI Link taps for a dictation shortcut

Status: accepted, amended 2026-12-31 for profiles, timed selection and Mic 2 audio recovery

Date: 2026-12-30

## Context

The Mini and Mic 3 receivers expose Link taps as USB volume controls. The Mic 2 transmitter in the Osmo Pocket 3 Creator Combo can report Link over Bluetooth. The existing dictation app already owns audio capture and a global toggle shortcut.

We considered three alternatives.

- A global volume-key hook would also see unrelated keyboards and headsets.
- A virtual microphone would introduce a driver and an audio pipeline for a feature that needs only a button.
- A transmitter key-test mode would require device commands and firmware-specific cleanup.

## Decision

Listen to one explicitly selected DJI source. Open only a matching USB Consumer Control collection exclusively so the same button cannot change system volume. For Bluetooth, use a paired Mic 2 and the serial service it advertises. Read status reports and skip audio. Leave [ADR 0001](0001-listen-only-hid.md) unchanged for the Ulanzi pad.

Deliver one keystroke per recognized gesture through the same sender as existing keystroke actions. Keep DJI events out of the Ulanzi gesture engine, shell commands, agent actions and device writer.

Device reports connection state separately from button readiness. Shortcuts owns per-model profiles. Practice accepts both an on-screen click and the real Link button. Separate recognizers share the timing logic so a preview cannot confirm a hardware gesture, authorize a mic or send a key. Opening either editing or practice while live pauses delivery and clears pending gestures.

The [reference app](https://github.com/Misakago/dji-vibe-mic/blob/18095998fc8a6bfbc1dd1662743eb6bb3efbe176/README.en.md) inspired the three tabs and two-press selector. Use the original [rest and pressed illustrations](https://github.com/Misakago/dji-vibe-mic/tree/4537889d22152d6c483829a0cc1f33cc8594733f/Resources/Practice) with [their license](../../THIRD_PARTY_NOTICES.txt). Leave audio and transcription to the user’s dictation app.

- **Dictation Only** sends the toggle immediately. **Multi-Tap** groups single, double and triple Link pulses only when extra shortcuts are assigned.
- **Timed Selector** runs one monotonic schedule for the visible highlight and the second-press decision. A nonactivating panel leaves focus with the current app. Confirm only when the observed press and its delivery land within the same visible beat. Cancel on expiry, focus change, interruption or a hidden panel. Only the timed Send action permits an unmodified Return.
- After timed Dictate, the next press toggles immediately. The app tracks only its own keystroke. A reset in Device clears the expectation if the user stopped dictation elsewhere.

## Mic 2 audio recovery

Opening the serial channel while macOS used Mic 2 for headset audio produced control packets with no button reports. Changing the defaults after opening did not recover that stream. A fresh open with idle audio produced valid Link status. Closing the channel could disconnect the whole Bluetooth link, including when the old report deadline closed it.

Wait for macOS to publish the matching audio device and for it to remain idle for five seconds. A missing profile or a failed open still has a deadline. Missing reports on an open channel now disarm delivery and cancel pending gestures without tearing down Bluetooth. The first fresh status after a gap reestablishes a baseline. The app still releases the channel on an explicit stop, sleep, exit or physical disconnect.

Observe the three default [Core Audio routes](https://developer.apple.com/documentation/coreaudio/kaudiohardwarepropertydefaultsystemoutputdevice) in memory. Never change them automatically. Show **Restore Audio** only when the previous destinations are known and available for every affected role. Recheck device identity and eligibility on click and skip a role if it has moved away from Mic 2. Keep output and system sounds independent even when both use the same speakers. Offer Sound settings as the fallback.

## Consequences

Every connection starts with delivery disabled. Require a successful physical test and explicit enable. To avoid repeating the test unnecessarily, remember one verified device in memory after enable. Match the Bluetooth device address or the USB service’s registry entry ID. Never log or persist this identity. A new receiver attachment, a different source or profile, changed mappings or timing, or restarting requires another physical test. A color or name change has no effect on the gesture. Reconnecting still requires explicit enable and permission to send keys.

Check [Core Graphics event posting](https://developer.apple.com/documentation/coregraphics/cgpreflightposteventaccess%28%29) at enable time and again before dispatch. [macOS 27.3 separates privacy controls](https://developer.apple.com/documentation/macos-release-notes/macos-27_3-release-notes), and accessibility trust for an individual app cannot establish global posting access. Only a user action opens Settings. A grant alone never enables delivery.

The app uses [UserDefaults](https://developer.apple.com/documentation/foundation/userdefaults). The selected source remains in `djiSource`, defaulting to Mic Mini USB. Ulanzi presets and `config.json` remain independent.

`DJIMicPreferences` reads a per-model property list at `djiProfiles.v2.<source>`, falling back to the v1 key when absent. Schema 2 keeps the selected index, names and tap shortcuts. It adds the mode, separate Send and Undo shortcuts and selector order, pace and tint. V1 profiles with extra taps open in Multi-Tap. All others open in Dictation Only. Editing writes v2 and leaves v1 intact. Missing or invalid records fall back to the legacy `djiShortcut` or Control–Option–Space. The first edit preserves the prior global shortcut for unconfigured mics.

Shared USB IDs cannot establish the transmitter model. Bluetooth headset audio can interrupt reports. The [manual checks](../../README.md#dji-hardware-checks) cover these limits and the [protocol notes](../../PROTOCOL.md#dji-mic-button-inputs) distinguish measured data from implementation choices.
