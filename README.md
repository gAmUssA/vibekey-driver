# VibeKey driver

Unofficial; not affiliated with or endorsed by Ulanzi.

Native macOS menu-bar app that replaces Ulanzi Studio for the Ulanzi VibeKey (USB "AU05", VID `0xFFF1`, PID `0x00DD`).
It reads the device's keyboard reports, listen-only, and maps each control's tap / double-tap / hold to shell commands, keystrokes, or actions on AI coding agents running in Rex terminals.
It never sends anything to the device. Protocol notes: [PROTOCOL.md](PROTOCOL.md).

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
3. Quit Ulanzi Studio and remove it from Login Items — while it runs, the device reports buttons only to Ulanzi Studio.

`scripts/bundle.sh` signs with your first "Apple Development" identity (override with `SIGN_IDENTITY`), so these grants survive rebuilds; without one it signs ad hoc and macOS may ask again after each build.

## Device setup

Button assignments live on the device. Set them once in Ulanzi Studio, then quit it for good.
Use keys that type nothing on their own (F13–F19) for controls this app should own; keys like Return also reach the focused app.

Current assignments:

| Control | Sends | Config `usage` |
|---|---|---|
| Dial left | F13 | `0x46` |
| Dial right | F14 | `0x47` |
| Dial click | F15 | `0x48` |
| Mic | Ctrl+Option+Space | `0x2c` + `["ctrl", "option"]` |
| Check | Return by default — reassign to **F16** | `0x6b` (expected; confirm via the menu) |
| X | Escape by default — reassign to **F17** | `0x6c` (expected; confirm via the menu) |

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
  - `{"agent": "approve" | "deny" | "focus"}` — see Agent actions
- A control with only `tap` fires on key-down with no delay; adding `doubleTap` delays `tap` by `double_tap_ms`
- Keystroke names: `a`–`z`, `0`–`9`, `f1`–`f20`, `return`, `escape`, `tab`, `space`, `delete`, `up`, `down`, `left`, `right`, `home`, `end`, `pageup`, `pagedown`

## Agent actions

Claude Code reports its state to Rex (`rex block call program_status`): `working`, `blocked`, `idle`, `done`.
VibeKey polls every Rex block, shows the number of blocked agents next to the menu-bar icon, and lists them in the menu (click one to jump to it).

| Action | Longest-waiting agent shows a tool prompt (`approve Bash: …`) | Any other blocked prompt (e.g. folder trust) |
|---|---|---|
| `approve` | sends `1` (Yes) | focuses it — never answered blind |
| `deny` | sends Escape (No) | focuses it |
| `focus` | focuses it | focuses it |

The same actions run from a shell, e.g. for a Stream Deck key:

```sh
build/VibeKey.app/Contents/MacOS/VibeKey --agent approve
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

Pass: all five observed.

`tools/sniff.swift` is a read-only capture instrument used to write PROTOCOL.md; the app does not use it.

## Icon

The icon follows macOS appearance: the white device in Light Mode, the black device in Dark Mode.

- `assets/icon/source.jpg` (black) and `assets/icon/source-white.jpg` (white, an edit of the black one) are AI-generated artwork — Google Gemini `gemini-3.1-flash-image`, carrying Google's SynthID watermark
- `assets/icon/icon.json` is an Icon Composer document: one layer per variant, shown or hidden by appearance
- `scripts/bundle.sh` cuts full-bleed layers with `scripts/make_icon.swift --full-bleed` and compiles them with `actool` into `Assets.car` plus an `AppIcon.icns` fallback
- Xcode before 26 cannot compile `.icon` files; `scripts/bundle.sh` then warns and ships the black icon only

Manual check: toggle System Settings → Appearance between Light and Dark and look at VibeKey in Finder.
