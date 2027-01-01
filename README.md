# VibeKey driver

Unofficial. Independent of Ulanzi and DJI.

Native macOS menu-bar app that replaces Ulanzi Studio for the Ulanzi VibeKey (USB "AU05", VID `0xFFF1`, PID `0x00DD`).
It reads the device's keyboard reports, listen-only, and maps each control's tap / double-tap / hold to shell commands, keystrokes, or actions on AI coding agents running in Rex terminals.
It changes the device only when you write a key or apply a preset, and otherwise just asks for its battery level. Protocol: [PROTOCOL.md](PROTOCOL.md). Agent guide: [AGENTS.md](AGENTS.md).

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
2. For shortcuts and push to talk, choose **Shortcut Permissions…**. See [Shortcut permissions](#shortcut-permissions) for the setting on your Mac.
3. Quit Ulanzi Studio and remove it from Login Items — while it runs, the device reports buttons only to Ulanzi Studio. It is not needed for anything else.

`scripts/bundle.sh` uses the first Apple Development identity by default. Set `SIGN_IDENTITY` to choose one. Without a certificate, it signs ad hoc and macOS may ask again after each build.

## Shortcut permissions

**DJI Mic… → Device → Send shortcuts → Open Settings…** and the menu’s **Shortcut Permissions…** open the privacy controls for sending keyboard events. You can test Link without granting this access. Bluetooth and Input Monitoring cover receiving button presses separately.

| macOS | Pane in System Settings → Privacy & Security |
|---|---|
| 27.3 and later | **System & App Protection Override** |
| 27.0 to 27.2 | **Device Control and Data Access** |
| 14 through 26 | **Accessibility** |

Review the scope before allowing access. Global keyboard shortcuts require macOS to accept synthetic keyboard events. Access to one app may be insufficient. [Apple explains the scope of System & App Protection Override](https://support.apple.com/en-us/149699).

If **Send shortcuts** still shows **Open Settings…** after an update, macOS may have an entry for an earlier build. Quit VibeKey. Remove only its outdated entry with **−** and use **+** to select the copy you run, such as `/Applications/VibeKey.app`. Relaunch it and check for **Allowed**. You still need to test Link and choose **Enable Shortcuts**.

## Menu

| Item | What it does |
|---|---|
| Status line | Shows the receiver connection, last reported charge and whether actions are paused. A sleeping pad may ignore the first request. Wake it with the power switch and choose **Customize VibeKey… → Check Battery**. VibeKey waits at least five seconds between requests and refreshes a reading over five minutes old on the next press. |
| **Mac Microphone** | Sets the Mac's default input. The VibeKey's own microphone is listed as **VibeKey (AU05)**. |
| **Pause Key Actions** | VibeKey stops acting on presses until you turn it off or relaunch. Keys stored on the device, such as the mic's dictation chord, still type. DJI shortcuts have their own stop. |
| **Launch at Login** | When macOS needs approval, choose **Allow Launch at Login…** to open Login Items. Keep the app where it is, because macOS opens that copy. |

## DJI Mic shortcuts

Choose a **single-press toggle** in your dictation app. The default is **Control–Option–Space**, the same shortcut as the VibeKey mic preset. Your dictation app chooses the audio input and handles transcription.

| Microphone | Connect to your Mac | What to check |
|---|---|---|
| DJI Mic Mini | USB receiver, paired with the transmitter | Use the transmitter’s Link button. The receiver’s button serves a different purpose. |
| DJI Mic 3 | USB receiver, paired with the transmitter | Start in two-channel mode. Four-channel receivers are recognized, but Link support in that mode needs hardware confirmation. |
| DJI Mic 2 | Direct Bluetooth from the transmitter | The [Osmo Pocket 3 Creator Combo](https://us.store.dji.com/products/osmo-pocket-3) includes this transmitter. A USB cable on the transmitter does not act like a receiver. |

Choose **DJI Mic…** from VibeKey’s menu. If the app is closed, `open /Applications/VibeKey.app --args --dji-settings` opens the installed copy directly to Device. You can try the pictured mic before connecting hardware.

1. In **Device**, choose the receiver or paired Mic 2. The connection label tells you what macOS sees. A green check means VibeKey has seen a real Link press. USB needs Input Monitoring. Bluetooth asks for access on the first test.
2. In **Shortcuts**, choose a profile and mode. Click the large keycaps or an action row to record a shortcut. Esc cancels. **Type Shortcut…** previews the keys before you save. For several actions, the arrow beside each row opens its editor and presets. Use Control, Option or Command with a key, or F1–F20. Only timed Send accepts Return by itself. Use the **…** menu to duplicate, rename or delete profiles.
3. In **Practice**, click the picture or focus it with Tab and press Space. The preview sends no keys. Choose **Test Link Button** to see where to press on the transmitter. Only a physical press counts toward verification.
4. Check [shortcut permissions](#shortcut-permissions), choose **Enable Shortcuts** and switch to your dictation app. Closing the window leaves enabled shortcuts running. Opening Shortcuts or Practice pauses them. Choose **Stop DJI Mic** in the menu to release the buttons.

<p>
  <img src="docs/images/dji-shortcuts.png" width="46%" alt="Mic 2 shortcuts with three timed actions and controls for order, beat length and highlight color">
  <img src="docs/images/dji-practice.png" width="46%" alt="Mic 2 practice preview with the Dictate action highlighted on the first beat">
</p>

| Mode | How to use Link |
|---|---|
| **Dictation Only** | Press once to start and again to stop. The existing **Dictation** profile keeps its immediate shortcut. |
| **Multi-Tap** | Tap about half a second apart. **Dictate & Edit** uses one tap to dictate, two to undo and three to redo. When extra actions are assigned, VibeKey waits 0.8 seconds after the first or second tap. A third tap completes the gesture immediately. |
| **Timed Selector** | Press once, then press again during the highlighted action. Wait to cancel. The defaults are Dictate, Send (Return) and Undo (⌘Z). Reorder them, change the highlight color or pick a beat length of 650, 850 or 1,100 ms. |

**Timed dictation** — Selecting Dictate makes the next press send the toggle immediately. VibeKey tracks its own toggle and cannot see your dictation app’s state. If you stopped another way, choose **Device → Reset** before the next press. **Send** presses the configured key in the active app. Return may submit a message. A change of foreground app, a hidden selector or a press spanning two actions cancels the selection. Try the timing in Practice first. The [reference app](https://github.com/Misakago/dji-vibe-mic/blob/18095998fc8a6bfbc1dd1662743eb6bb3efbe176/README.en.md) warns that rapid double presses can switch the original Mic Mini into receiver mode.

**Reconnecting** starts with shortcuts off. After you test and enable a mic, VibeKey can reuse the test during this launch for the same paired Mic 2 or USB attachment. Click **Test Link Button**, then **Enable Shortcuts** when you see **Link already tested**. Test again after restarting, changing devices, profiles, actions or timing, or unplugging a receiver. A new name or highlight color keeps the test. Two transmitters sharing a receiver can produce the same button event.

**Mic 2 pairing** — Disconnect the transmitter from the camera or receiver. If the status light is green, hold Record for three seconds to switch to Bluetooth. Hold Link for two seconds until the light flashes blue quickly. Connect **DJI-MIC2-XXXXXX** in System Settings → Bluetooth. See [DJI’s pairing diagram, page 22](https://dl.djicdn.com/downloads/DJI_Mic_2/20240426/UM/DJI_Mic_2_User_Manual_V1.2_EN.pdf#page=22).

**If Mic 2 shows Link unavailable**, check the indicators with the DJI logo facing you. Solid red on the right means low battery. Solid red on the left means the transmitter is recording. See [DJI’s LED diagram, pages 6 and 7](https://dl.djicdn.com/downloads/DJI_Mic_2/20240426/UM/DJI_Mic_2_User_Manual_V1.2_EN.pdf#page=6). After charging, choose **Bluetooth Settings…**, disconnect the transmitter and reconnect it. Wait for it to appear under Sound.

**If Mac audio switches to Mic 2**, use **Restore Audio** on Device or Practice. Review the listed destinations first. VibeKey remembers the previous input, output and alert devices during this launch. It changes only routes still assigned to Mic 2 when you click. If you opened VibeKey after the switch or a previous device is missing, use **Sound Settings…** to choose other devices. Close any app still using Mic 2 for audio.

**Testing Mic 2** takes a few seconds. VibeKey waits for five seconds of idle audio before it opens the button channel. Wait for **Press Link on the transmitter**, then press and release deliberately. Some very short taps never appear in the mic’s status reports. A paused test can continue once audio is free. If an open stream goes quiet, VibeKey cancels pending gestures and waits for reports with shortcuts off. If reports never return, stop the test and retry after checking Sound. Explicitly stopping or closing a test can make Mic 2 reconnect briefly and macOS can switch audio again.

**Audio and privacy.** USB button access is exclusive while listening to prevent system volume changes. You can select the USB receiver as your dictation input. VibeKey skips the Bluetooth voice payload without decoding, saving or forwarding it. It sends no DJI control commands. **Mac Microphone** changes the default input you choose. **Restore Audio** restores the listed routes only when you click it.

These integrations use [community protocol observations](PROTOCOL.md#dji-mic-button-inputs). Firmware support varies. A successful physical test on your setup is the compatibility check.

## Device setup

Quit Ulanzi Studio and open **Customize VibeKey…** (⌘,). Click a button on the drawing, the center of the dial, or a turn arrow. A physical press also selects a control and can still run its assigned action. **Finish** changes only the drawing.

![Customize VibeKey showing Check, its three Mac actions and the pad shortcut F16](docs/images/vibekey-controls.png)

*Preview with the Claude Code + Codex preset and a simulated battery reading.*

### Mac actions

Choose what each gesture does on this Mac. **No Action** and Rex choices take effect immediately. For a shortcut or shell command, review the draft and choose **Save**. **Cancel** keeps the previous action. Press Esc during recording to stop capturing keys.

For push to talk, select **Mic → Set Up Push to Talk…** or **Hold a Shortcut…** on another button. Record or type the key your app expects, such as `fn` or `ctrl+fn`. Saving replaces the button’s other gestures. VibeKey holds the shortcut until you release the button. Choose **No Action** to assign separate gestures again.

### Pad shortcut

The pad also types a shortcut directly into the active app. If your dictation app already responds to that shortcut, you can leave Mac actions off. If you use a Mac action for push to talk, choose an unused function key for the pad to avoid triggering dictation twice.

Click the key field to record a shortcut, or open **Common Keys** for Escape and F13–F20. **Revert** discards the draft. **Write to Device** stores the shortcut on the pad. Return alone does not write a pad shortcut.

**Keep config.json in sync** makes Mac actions listen for the new key. If you turn it off or the config update fails, **Sync to Mac** copies the last confirmed key to `config.json` without another pad write. VibeKey remembers that difference until the receiver disconnects or you quit the app.

You can also write a key from a shell.

```sh
build/VibeKey.app/Contents/MacOS/VibeKey --bind check f16
build/VibeKey.app/Contents/MacOS/VibeKey --bind x f17
```

Controls: `mic`, `check`, `x`, `dial-click`, `dial-right`, `dial-left`. Keys: same names as `keystroke` below, F1–F24, with optional `ctrl+`, `shift+`, `option+`, `cmd+`.
The command prints the device's acknowledgements and fails if any is missing.

These bindings avoid typing text. Check for conflicting shortcuts in other apps.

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

VibeKey creates `~/.config/vibekey/config.json` with defaults on first launch. The editor updates this file when you save Mac actions, sync a pad shortcut or apply a preset. It backs up the file as `config.json.bak` on the first edit of a session and before applying a preset. If you edit the file yourself, choose **Reload Config**.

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
  - `{"keystroke": "…"}` sends a key chord and needs [shortcut permissions](#shortcut-permissions)
  - `{"holdKeystroke": "…"}` — goes down with the button and up on release, for push-to-talk. Allowed only under `tap`, as the control's only action
  - `{"agent": "approve" | "approveAlways" | "deny" | "focus", "app": "claude-code" | "codex"}` — `app` optional; see Agent actions
- A control with only `tap` fires on key-down with no delay; adding `doubleTap` delays `tap` by `double_tap_ms`
- Keystroke names: `a`–`z`, `0`–`9`, `f1`–`f20`, `return`, `escape`, `tab`, `space`, `delete`, `up`, `down`, `left`, `right`, `home`, `end`, `pageup`, `pagedown`, `fn`
- `fn` works alone or as a modifier (`fn+space`), in `keystroke` and `holdKeystroke` only — the device cannot store it. A held shortcut does not auto-repeat

## Presets

Choose **Customize VibeKey… → Preset**, review the changes and confirm **Apply to Device**. The command `VibeKey --preset <id>` applies a preset immediately.
Each preset writes shortcuts to all six controls and replaces their Mac actions. The mic keeps ⌃⌥Space for dictation. VibeKey saves the previous configuration in `config.json.bak`.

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

1. Launch the app with the receiver plugged in. The menu shows **Receiver connected**.
2. Turn the dial one detent; the menu shows **Last: dial-left tap** or **dial-right tap**.
3. Press and hold the dial click past `hold_ms`; the menu shows **Last: dial-click hold**.
4. Press the mic button; your dictation app still starts (the app does not swallow keys).

5. With a Claude Code agent waiting on a tool prompt in Rex, the menu-bar icon shows `1`; press the approve control and the agent proceeds.

6. With Ulanzi Studio quit, `VibeKey --bind check f16` prints two `ack` lines; pressing Check then shows **Last: approve tap**.
7. Open **Customize VibeKey…**. Pressing Check selects it on screen. Writing F16 with sync on shows **The pad now sends F16.** and keeps the config in sync.

8. Check the battery percentage in the menu and editor. If no reading appears, wake the pad and choose **Check Battery**.
9. On Check, choose **Hold a Shortcut…**, record your push-to-talk key and save. The key stays down until you release Check, unplug the device or choose **Pause Key Actions**.
10. **Pause Key Actions** dims the icon and Check does nothing; turning it off restores it.
11. **Mac Microphone** checks the same device as System Settings → Sound → Input, and picking another changes it there.
12. **Launch at Login** adds VibeKey under System Settings → General → Login Items, and turning it off removes it.

Pass: all twelve observed.

### DJI hardware checks

CI uses a simulated shortcut sender. The Practice picture also works without a mic.

1. Choose Timed Selector. Click the picture twice to choose an action. Verify that no key is sent, the physical press count is unchanged and waiting through all three beats cancels.
2. For each source, follow [DJI Mic shortcuts](#dji-mic-shortcuts). On first use, verify that only a mapped gesture on the actual transmitter enables the button. Check USB volume and unrelated keyboards’ volume keys.
3. In Dictation Only, focus a blank document and press Link twice at least a second apart. Expect one start and one stop. Confirm the VibeKey mic key still works.
4. Duplicate **Dictate & Edit**, change a key and test each tap count. Change the mode, then change it back and check the saved keys.
5. In Timed Selector, choose Undo first. Verify the shortcut follows Undo. Use a blank document for live tests. Check the selector leaves focus alone, cancels on an app switch and dismisses on timeout.
6. Disconnect, stop from the menu, sleep and relaunch. Check that none automatically sends a key. Confirm test reuse only for a previously enabled, unchanged device during one launch. Recheck the Mac’s audio routes after reconnecting.
7. With VibeKey already open, connect Mic 2. If macOS selects it for sound, start a test. Confirm it stays paused past 13 seconds with no keys and no automatic route changes. Check the listed devices, click **Restore Audio** and verify only the affected routes change. Wait for the Link prompt. Check that idle time and a deliberate Link press leave Bluetooth connected.

`tools/sniff.swift` is a read-only capture instrument used to write PROTOCOL.md; the app does not use it.

## Icon

The icon follows macOS appearance: the white device in Light Mode, the black device in Dark Mode.

- `assets/icon/source.jpg` (black) and `assets/icon/source-white.jpg` (white, an edit of the black one) are AI-generated artwork — Google Gemini `gemini-3.1-flash-image`, carrying Google's SynthID watermark
- `assets/icon/icon.json` is an Icon Composer document: one layer per variant, shown or hidden by appearance
- `scripts/bundle.sh` cuts full-bleed layers with `scripts/make_icon.swift --full-bleed` and compiles them with `actool` into `Assets.car` plus an `AppIcon.icns` fallback
- Xcode before 26 cannot compile `.icon` files; `scripts/bundle.sh` then warns and ships the black icon only

Manual check: toggle System Settings → Appearance between Light and Dark and look at VibeKey in Finder.
