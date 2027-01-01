# Changelog

## 0.10.2 (2026-12-31)

- VibeKey checks whether macOS lets it send keyboard events before enabling DJI shortcuts or sending keys. Link button tests still work without this permission.
- **Open Settings…** and **Shortcut Permissions…** open the same privacy pane. VibeKey shows the pane name for your macOS version and explains how to replace an outdated entry.
- Launch VibeKey with `--dji-settings` to open the DJI window with shortcut delivery off.

## 0.10.1 (2026-12-31)

- Customize VibeKey separates Mac actions from the shortcut the pad types. Choose **Set Up Push to Talk…** on Mic or **Hold a Shortcut…** on another button.
- Record or type a shortcut, then save or cancel. VibeKey waits for Save before replacing gestures or storing a shell command.
- **Check Battery** lets you retry after waking the pad. **Sync to Mac** can update a mismatched shortcut without writing to the pad again.
- The editor supports standard Mac text shortcuts and keyboard navigation. The menu and editor both show when key actions are paused.

## 0.10.0 (2026-12-31)

- Battery level and charging state in the menu and the Customize window.
- Hold-to-talk: **Hold a shortcut while pressed…** (`holdKeystroke`) keeps a shortcut down for as long as you hold a VibeKey button.
- Record and send Fn / Globe, alone or in a combination.
- New menu items: **Launch at Login**, **Pause Key Actions** and **Mac Microphone**, which sets the Mac's default input.
- Unplugging the VibeKey mid-press no longer leaves that control ignoring its next press.

## 0.9.2 (2026-12-31)

- Wait for Mic 2 headset audio to release before opening the Link button channel. If reports stop, pause shortcuts and keep the open channel intact.
- Offer Restore Audio on Device and Practice when macOS switches to Mic 2. Check the previous input, output and alert devices before restoring only the affected routes.
- Cancel pending gestures on signal loss. When reports return, VibeKey returns to test mode.

## 0.9.1 (2026-12-31)

- Device distinguishes a Bluetooth or USB connection from a verified Link button. If a test fails, VibeKey offers relevant Mac settings and a retry.
- The resizable DJI window shows larger keycaps, a dedicated dictation editor and a Link marker on the transmitter. Practice and the floating selector highlight the current action.
- The shortcut editor opens with the saved key, preview and Save button in sync. Return and Save both validate the entry. Cancelling keeps the current shortcut.

## 0.9.0 — 2026-12-31

- Set up DJI microphones in Device, edit per-mic profiles in Shortcuts and try the pictured transmitter in Practice without sending keys.
- Choose Dictation Only, Multi-Tap or Timed Selector. The timed mode highlights Dictate, Send and Undo over the active app. Customize the keys, order, speed and color.
- Keep existing single and multi-tap profiles. Reuse a successful test for the same mic and bindings during this launch. Sending shortcuts always requires explicit enable.

## 0.8.0 — 2026-12-30

- Customize single, double and triple Link taps from each mic’s picture. Duplicate, rename or delete local profiles for Mic Mini, Mic 2 and Mic 3. The default profile keeps your existing single-tap shortcut.
- Read the 22-byte Bluetooth status sent by a Pocket 3 combo Mic 2. Distinguish a stalled connection from a quiet channel or missing Link reports.
- Test the recognized shortcut before enabling it. Changing a profile cancels pending taps.

## 0.7.0 — 2026-12-30

- **DJI Mic…** maps the transmitter’s Link button to a configurable dictation shortcut for Mic Mini and Mic 3 USB receivers and a paired Mic 2 over Bluetooth.
- Test taps before enabling shortcuts on each connection. The [DJI input design](docs/adr/0003-dji-mic-shortcuts.md) keeps the existing audio setup and Ulanzi bindings intact.

## 0.6.0 — 2026-12-16

- Presets for Claude Code, Codex, and both: one click (or `VibeKey --preset`) writes the device keys and all actions
- Codex support: command approvals detected from Codex's Rex status (no `id`), startup prompts still only focused
- `approveAlways` agent action (option 2, "don't ask again") and per-agent scope (`"app": "codex"`)

## 0.5.0 — 2026-12-16

- **Customize VibeKey…** replaces Bind Keys: a live drawing of the device (selects and animates on real presses), a key recorder that writes to the device, and pickers for what tap, double-tap and hold do
- Device finish setting: black, white, or follow appearance
- `DESIGN.md` records the visual direction, taken from the app icon

## 0.4.0 — 2026-12-16

- **Bind Keys…** window: record or type a key per control, write it to the device, and optionally point the matching config control at it

## 0.3.0 — 2026-12-16

- `VibeKey --bind <control> <keys>` writes key bindings to the device over Ulanzi's vendor protocol (`docs/adr/0002-write-bindings-over-vendor-protocol.md`) — Ulanzi Studio is no longer needed
- `PROTOCOL.md` documents the decoded protocol: TEA-encrypted `0x55` reports, message layout, control slots, binding entries
- `docs/reverse-engineering.md` and `tools/iokitlog.c` record how to re-derive it
- `AGENTS.md` for coding agents working on the repo

## 0.2.0 — 2026-12-16

- Agent actions: `approve`, `deny` and `focus` act on the longest-waiting Claude Code agent in Rex, using the status Claude Code reports to Rex
- Menu-bar badge and menu list of waiting agents
- `VibeKey --agent approve|deny|focus` command-line mode
- Menu shows unmapped key codes, for reading new device assignments
- `scripts/bundle.sh` signs with an Apple Development identity when one exists, so privacy grants survive rebuilds
- Default config moves approve / deny to F16 / F17 (`0x6b` / `0x6c`)
- App icon: `assets/icon/source.jpg` (generated with Gemini `gemini-3.1-flash-image`), turned into `AppIcon.icns` by `scripts/make_icon.swift` during `scripts/bundle.sh`
- White-device icon variant; the icon follows Light / Dark Mode through an Icon Composer `Assets.car`

## 0.1.0 — 2026-12-15

- Menu-bar app reading the VibeKey keyboard interface, listen-only (`docs/adr/0001-listen-only-hid.md`)
- Tap / double-tap / hold gestures mapped to shell commands or keystrokes from `~/.config/vibekey/config.json`
- Protocol notes from device captures in `PROTOCOL.md`
