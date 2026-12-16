# Changelog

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
