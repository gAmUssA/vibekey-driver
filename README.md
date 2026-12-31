# VibeKey driver

Unofficial. Independent of Ulanzi and DJI.

Native macOS menu-bar app that replaces Ulanzi Studio for the Ulanzi VibeKey (USB "AU05", VID `0xFFF1`, PID `0x00DD`).
It reads the device's keyboard reports, listen-only, and maps each control's tap / double-tap / hold to shell commands, keystrokes, or actions on AI coding agents running in Rex terminals.
It writes to the device only when you run `--bind`. Protocol: [PROTOCOL.md](PROTOCOL.md). Agent guide: [AGENTS.md](AGENTS.md).

You can also use a [DJI transmitter’s Link button](#dji-mic-shortcuts) to toggle your existing dictation app. This works independently of the Ulanzi pad.

## Prerequisites

- macOS 14 or later
- Xcode 16+ command-line tools (Swift 6) — `xcode-select --install`

## Run

```sh
scripts/bundle.sh          # builds build/VibeKey.app
open build/VibeKey.app     # menu-bar icon appears
```

Stop it from the menu bar: **Quit VibeKey**.

First launch:

1. System Settings → Privacy & Security → **Input Monitoring** → enable VibeKey, then relaunch it.
2. For `keystroke` actions: menu → **Grant Accessibility…** → enable VibeKey.
3. Quit Ulanzi Studio and remove it from Login Items — while it runs, the device reports buttons only to Ulanzi Studio. It is not needed for anything else.

`scripts/bundle.sh` signs with your first "Apple Development" identity (override with `SIGN_IDENTITY`), so these grants survive rebuilds; without one it signs ad hoc and macOS may ask again after each build.

## DJI Mic shortcuts

Choose a **single-press toggle** in your dictation app. The default is **Control–Option–Space**, the same shortcut as the VibeKey mic preset. Your dictation app chooses the audio input and handles transcription.

| Microphone | Connect to your Mac | What to check |
|---|---|---|
| DJI Mic Mini | USB receiver, paired with the transmitter | Use the transmitter’s Link button. The receiver’s button serves a different purpose. |
| DJI Mic 3 | USB receiver, paired with the transmitter | Start in two-channel mode. Four-channel receivers are recognized, but Link support in that mode needs hardware confirmation. |
| DJI Mic 2 | Direct Bluetooth from the transmitter | The [Osmo Pocket 3 Creator Combo](https://us.store.dji.com/products/osmo-pocket-3) includes this transmitter. A USB cable on the transmitter does not act like a receiver. |

1. Connect the mic, choose **DJI Mic…** in the VibeKey menu, then select its model and profile. **Dictation** sends a shortcut immediately on each tap. **Dictate & Edit** starts with the same shortcut, plus Undo (⌘Z) on a double tap and Redo (⇧⌘Z) on a triple tap.
2. Click **Link** on the picture or click a shortcut to record it. Use Control, Option or Command with a key, or F1–F20. Esc cancels. If another app intercepts a shortcut, choose **Type…** and enter it by name, such as `ctrl+option+d`. The arrow beside a row offers common shortcuts and **No Action** for the extra gestures.
3. Click **Start Test**. USB needs Input Monitoring. Bluetooth asks for access on first use. Tap **Link** briefly on the transmitter. Check the tap count and the recognized shortcut. No keys are sent in test mode.
4. Choose **Enable Shortcuts** after a successful test. If needed, grant Accessibility from the VibeKey menu. You can now close the window. Choose **Stop DJI Mic** in the menu to release the buttons.

**Tap timing** — For profiles with multiple gestures, tap about half a second apart. VibeKey waits 0.8 seconds after the first or second tap and recognizes a triple tap immediately. Only the matching shortcut fires. To restore instant single taps, clear both extra gestures. Avoid holding Link or pressing it in rapid succession, which can change the mic’s mode.

**Profiles** — The **…** menu beside Profile duplicates, renames and deletes profiles. Changes save automatically on this Mac, separately for each model. Switch profiles or microphones, disconnect, sleep or relaunch and you’ll need another test. Closing the window during a test stops listening. Connect one receiver or transmitter of the chosen type. Two transmitters sharing a receiver can produce the same button event.

**Mic 2 pairing** — Disconnect the transmitter from the camera or receiver. If the status light is green, hold Record for three seconds to switch to Bluetooth. Hold Link for two seconds until the light flashes blue quickly. Connect **DJI-MIC2-XXXXXX** in System Settings → Bluetooth. See [DJI’s pairing diagram, page 22](https://dl.djicdn.com/downloads/DJI_Mic_2/20240426/UM/DJI_Mic_2_User_Manual_V1.2_EN.pdf#page=22).

**If Mic 2 says Connected but the channel won’t open** — In System Settings → Bluetooth, disconnect the transmitter and connect it again. Wait for it to appear under Sound. macOS can switch input and output to the Mic 2 after connecting or stopping a test. Set both to other devices, let the connection settle for a few seconds, then start a fresh test. Using Mic 2 for headset audio can interrupt its button reports.

**Audio and privacy** — USB button access is exclusive while listening to prevent system volume changes. You can select the USB receiver as your dictation input. VibeKey skips the Bluetooth voice payload without decoding, saving or forwarding it. It never changes audio settings or sends DJI control commands.

These integrations use [community protocol observations](PROTOCOL.md#dji-mic-button-inputs). Firmware support varies. A successful physical test on your setup is the compatibility check.

## Device setup

Each control types a stored key binding. Set them from VibeKey itself (Ulanzi Studio must be quit):

- **Menu → Customize VibeKey…** (⌘,) — a drawing of your VibeKey; click a control, or press it on the device, to select it.
  - **Device sends**: click the key field and press keys (Esc cancels; Escape itself is under **Presets**), then **Write to Device**. **Keep config.json in sync** points the matching config control at the new key; the first change of a session keeps `config.json.bak`.
  - **VibeKey does**: pick what tap, double-tap and hold do — approve, deny or jump to the waiting agent, press a shortcut, or run a shell command. Saved to `config.json` immediately.
  - **Finish** (bottom left) draws the black or white device, or follows Light/Dark Mode.
- Or from a shell:

```sh
build/VibeKey.app/Contents/MacOS/VibeKey --bind check f16
build/VibeKey.app/Contents/MacOS/VibeKey --bind x f17
```

Controls: `mic`, `check`, `x`, `dial-click`, `dial-right`, `dial-left`. Keys: same names as `keystroke` below, F1–F24, with optional `ctrl+`, `shift+`, `option+`, `cmd+`.
The command prints the device's acknowledgements and fails if any is missing.

Recommended bindings — keys that type nothing on their own, so only VibeKey reacts:

| Control | Binding | Config `usage` |
|---|---|---|
| Dial left | F13 (PrintScreen) | `0x46` |
| Dial right | F14 (Scroll Lock) | `0x47` |
| Dial click | F15 (Pause) | `0x48` |
| Mic | Ctrl+Option+Space (for a dictation app) | `0x2c` + `["ctrl", "option"]` |
| Check | F16 | `0x6b` |
| X | F17 | `0x6c` |

Avoid Ulanzi Studio's F16/F17: its picker sends Insert (`0x49`) and Home (`0x4a`), and Home scrolls the focused window.
Pressing a key no control maps shows **Last: unmapped key 0x..** in the menu — use that value as `usage`.

## Config

`~/.config/vibekey/config.json`, written with defaults on first launch. Edit it, then menu → **Reload Config**.
Operator-owned: the app writes it only when it is missing.

```json
{
  "schema_version": 1,
  "hold_ms": 400,
  "double_tap_ms": 300,
  "controls": [
    { "name": "dial-click", "usage": "0x48",
      "actions": { "tap": { "shell": "rex focus next --wrap" }, "hold": { "keystroke": "ctrl+c" } } }
  ]
}
```

- `schema_version` (required): `1`
- `hold_ms`, `double_tap_ms` (optional): gesture timing
- `usage`: HID keyboard usage the device sends, decimal or `"0x.."` hex
- `modifiers` (optional): `ctrl`, `shift`, `option`, `cmd` — must match what the device holds with the key
- `actions`: any of `tap`, `doubleTap`, `hold`; each is one of:
  - `{"shell": "…"}` — run by `zsh -lc`
  - `{"keystroke": "…"}` — synthesized key chord (needs Accessibility)
  - `{"agent": "approve" | "approveAlways" | "deny" | "focus", "app": "claude-code" | "codex"}` — `app` optional; see Agent actions
- A control with only `tap` fires on key-down with no delay; adding `doubleTap` delays `tap` by `double_tap_ms`
- Keystroke names: `a`–`z`, `0`–`9`, `f1`–`f20`, `return`, `escape`, `tab`, `space`, `delete`, `up`, `down`, `left`, `right`, `home`, `end`, `pageup`, `pagedown`

## Presets

One click sets up the whole device for an agent: **Customize VibeKey… → Preset**, or `VibeKey --preset <id>`.
Every preset writes inert keys to the device (mic keeps ⌃⌥Space for dictation) and replaces the six controls' actions; `config.json.bak` keeps the previous config.

| Control | Claude Code (`claude-code`) | Codex (`codex`) | Claude Code + Codex (`agents`) |
|---|---|---|---|
| Check tap / double-tap / hold | approve / approve and don't ask again / jump to agent | same, Codex only | same, any agent |
| X tap / hold | deny / Escape (interrupt) | same, Codex only | same, any agent |
| Dial left / right | ↑ / ↓ (walk prompt options) | same | same |
| Dial click tap / double / hold | jump to agent / ⇧Tab (cycle permission mode) / next Rex pane | jump to agent / — / next Rex pane | jump to agent / — / next Rex pane |
| Mic | dictation chord only | same | same |

## Agent actions

Claude Code and Codex report their state to Rex (`rex block call program_status`): `working`, `blocked`, `idle`, `done`.
VibeKey polls every Rex block, shows the number of blocked agents next to the menu-bar icon, and lists them in the menu (click one to jump to it).

| Action | Longest-waiting agent shows a command prompt | Any other blocked prompt (folder trust, hook review) |
|---|---|---|
| `approve` | sends `1` (Yes) | focuses it — never answered blind |
| `approveAlways` | sends `2` (Yes, and don't ask again) | focuses it |
| `deny` | sends Escape (No) | focuses it |
| `focus` | focuses it | focuses it |

- Command prompts: Claude Code reports `msg: "approve <Tool>: …"`; Codex reports `app: "codex"` with no `id` (its startup prompts carry ids such as `startup/trust`).
- Add `"app": "claude-code"` or `"app": "codex"` to an agent action to act only on that agent, e.g. `{"agent": "approve", "app": "codex"}`.

The same actions run from a shell, e.g. for a Stream Deck key:

```sh
build/VibeKey.app/Contents/MacOS/VibeKey --agent approve          # any agent
build/VibeKey.app/Contents/MacOS/VibeKey --agent approve codex    # Codex only
```

## Test

```sh
swift test
```

`VibeKeyCore` (report decoding, gestures, config, engine) is unit-tested with reports captured from the device.

### Manual validation (not CI-testable)

`Sources/VibeKey/HIDListener.swift`, `ActionRunner.swift` and `main.swift` need the physical device and macOS privacy permissions:

1. Launch the app with the device plugged in; the menu shows **VibeKey: connected**.
2. Turn the dial one detent; the menu shows **Last: dial-left tap** or **dial-right tap**.
3. Press and hold the dial click past `hold_ms`; the menu shows **Last: dial-click hold**.
4. Press the mic button; your dictation app still starts (the app does not swallow keys).

5. With a Claude Code agent waiting on a tool prompt in Rex, the menu-bar icon shows `1`; press the approve control and the agent proceeds.

6. With Ulanzi Studio quit, `VibeKey --bind check f16` prints two `ack` lines; pressing Check then shows **Last: approve tap**.
7. Menu → **Customize VibeKey…**: pressing Check on the device selects it on screen; **Write to Device** shows "Device now sends F16 · config already matched".

Pass: all seven observed.

### DJI hardware checks

CI exercises the button logic and controller with a simulated shortcut sender. Testing the actual IOKit and Bluetooth listeners, the DJI window and macOS event delivery requires hardware and user-granted permissions.

1. For each source, follow [DJI Mic shortcuts](#dji-mic-shortcuts). Check that **Enable Shortcuts** stays unavailable until a mapped gesture finishes, and that three spaced taps count exactly three times. Verify system volume stays unchanged on USB.
2. With a blank document focused, enable the shortcut and tap Link twice at least a second apart. Expect one start and one stop in the dictation app. Confirm other keyboards’ volume keys still work.
3. Unplug the receiver or disconnect Bluetooth. Check that listening stops and reconnecting alone sends nothing. Repeat with **Stop DJI Mic**, sleep and relaunch. Retest before enabling each time.
4. Duplicate **Dictate & Edit**, change one shortcut, and try each gesture in test mode. Expect one matching result for each group. Switch mics and back, then relaunch. Verify that the selected profile and shortcuts persist and listening stays off.
5. Confirm the VibeKey mic key still works with DJI listening. Check the VibeKey config and the Mac’s input and output after reconnecting.

`tools/sniff.swift` is a read-only capture instrument used to write PROTOCOL.md; the app does not use it.

## Icon

The icon follows macOS appearance: the white device in Light Mode, the black device in Dark Mode.

- `assets/icon/source.jpg` (black) and `assets/icon/source-white.jpg` (white, an edit of the black one) are AI-generated artwork — Google Gemini `gemini-3.1-flash-image`, carrying Google's SynthID watermark
- `assets/icon/icon.json` is an Icon Composer document: one layer per variant, shown or hidden by appearance
- `scripts/bundle.sh` cuts full-bleed layers with `scripts/make_icon.swift --full-bleed` and compiles them with `actool` into `Assets.car` plus an `AppIcon.icns` fallback
- Xcode before 26 cannot compile `.icon` files; `scripts/bundle.sh` then warns and ships the black icon only

Manual check: toggle System Settings → Appearance between Light and Dark and look at VibeKey in Finder.
