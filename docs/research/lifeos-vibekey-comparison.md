# Gap analysis: LifeOS Vibekey for Mac

Compared 2026-12-31: this repo at `8d93678` (0.9.0) against [Vibekey for Mac](https://vibekey.lifeos.md) 0.1.22 (build 20), a closed-source third-party app.

Status: 0.10.0 adds battery, hold-to-talk, Fn, launch at login, pause and the microphone picker. The tables describe 0.9.0. Lights, sleep timer, keep awake, noise reduction and a notarized release are still open.

Method: its website, docs, [changelog](https://vibekey.lifeos.md/changelog/) and privacy page, plus the bundle's metadata, UI strings and imported symbols. The app was never launched and nothing was sent to a device, so its features are claims, not observed behavior.

## Missing here

| Feature | LifeOS | This repo | Needed |
|---|---|---|---|
| Battery and charging | Settings and menu bar | None. `0b 7b … 5a …` is only suspected to be battery | Decode the status report |
| Lights | Mode (all on, all off, work mode) and brightness | None | Capture the messages, then device writes |
| Sleep timer | Off, 1–4 hours | None | Capture the messages, then device writes |
| Keep awake | Periodic messages; its UI cites a five-minute idle sleep | None | Find a poll that does not enter app mode |
| Noise reduction | On/off | None | Capture the messages, then device writes |
| Microphone picker | Sets the Mac's default input | None | CoreAudio, no protocol work |
| Fn / Globe key | Recordable, and the default for the mic button | `Keystroke` and `ModifierSet` have no Fn | Synthesized Fn event |
| Press and release forwarding | Separate down and up, so hold-to-talk works with any mapping | Works for keys stored on the device; `keystroke` actions send down and up together | Pass-through action type |
| Launch at login | Yes | None | `SMAppService` |
| Pause mapping | Toggle | None (quit the app) | Menu item |
| Install and updates | Notarized DMG, verified in-app updates | Build from source; no GitHub releases | Developer ID, notarized release |
| Settings sync | iCloud Drive | None | Low value: `config.json` can live in dotfiles |
| Languages, macOS | English, two Chinese; macOS 13+ | English; macOS 14+ | Low value |

## Only here

- Tap, double-tap and hold per control; LifeOS maps one shortcut per control
- Shell commands, and approve / deny / focus for Claude Code and Codex in Rex
- Presets, waiting-agent badge, CLI, editable JSON config
- Writes keys to the device, so they work with no app running
- DJI Mic Link button support
- Open source, with a documented protocol

LifeOS's docs and strings mention none of these.

## Architecture difference

LifeOS says it reads the receiver's dedicated HID channel after a "secure handshake", and its binary has a heartbeat timer. That points to **app mode** (inferred, not captured). This repo uses **standalone mode**: keys stored on the device, read listen-only (ADR 0001, 0002).

| | App mode | Standalone (ours) |
|---|---|---|
| Return / Escape reaching the focused app | Not typed by the device | Needs inert keys stored first |
| App not running | Controls should revert to stored keys | Stored keys work |
| Traffic | Continuous heartbeat | None |

Battery, lights and sleep may not require app mode: `--bind` already sends set messages without a heartbeat. ADR 0002 assumed app mode for LEDs and battery; test that before changing architecture.

## Protocol leads

Ulanzi's `Ulanzi_Studio.dylib` exposes `getDeviceBattery`, `getDeviceSleepTime` / `setDeviceSleepTime` and `setDeviceIndicatorLight…` (mode, brightness, per-light type, time and breathing), and names a `sys_mic_nr_level_t` structure. Symbols show the operations exist in the SDK, not that this model supports each one. Battery and the sleep-timer read are now decoded (`PROTOCOL.md`); neither needs app mode. The messages that change settings are still unknown.

## Suggested order

1. **Launch at login, pause, Fn, pass-through keys.** No protocol work.
2. **Battery**, read-only. Compare the suspected byte with Ulanzi Studio's reading at two charge levels and while charging.
3. **Sleep timer and lights.** Capture Ulanzi Studio changing one setting at a time, add fixtures and an ADR, then write with the owner's OK. Lights could then show agent state: waiting, working, done.
4. **Noise reduction and microphone picker.**
5. **Notarized release**, if other people should install it.

Skip iCloud sync, localization and macOS 13 until someone asks.
