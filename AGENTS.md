# AGENTS.md

Guide for coding agents working on this repo. Humans: start with README.md.

## What this is

- macOS menu-bar app (Swift 6, SwiftPM, no dependencies) replacing Ulanzi Studio for the Ulanzi VibeKey macro pad (USB `AU05`, VID `0xFFF1`, PID `0x00DD`)
- `Sources/VibeKeyCore` — pure logic: report decoding, gestures, config, agent picking, the TEA vendor protocol. Everything here is unit-tested.
- `Sources/VibeKey` — AppKit/IOKit glue: HID listener, device writer, Rex client, menu. Needs the physical device; manual checks are in README.
- `PROTOCOL.md` is the device protocol; `docs/reverse-engineering.md` is how it was derived; `docs/adr/` records decisions.

## Commands

- Build: `swift build`
- Test: `swift test` — check the reported test count, not only the exit code
- App bundle: `scripts/bundle.sh` → `build/VibeKey.app` (signs with an Apple Development identity if present)
- Run: `open build/VibeKey.app`
- One-shot CLI: `build/VibeKey.app/Contents/MacOS/VibeKey --agent approve|deny|focus` and `--bind <control> <keys>`

## Rules for this repo

- Never send anything to the device without the user's explicit OK for that write. `--bind` and presets write; sniffing and the app's battery request (ADR 0004) do not. Any other automatic message needs its own ADR.
- Quit Ulanzi Studio before device work: while it runs it polls the device into app mode and re-pushes its own bindings.
- Keep the menu-bar app listen-only on interface 2 (ADR 0001, amended by ADR 0002); device writes go through `DeviceWriter` only, on a user action.
- New protocol knowledge goes into `PROTOCOL.md` with a captured fixture and a test in `Tests/VibeKeyCoreTests`.
- Agent actions answer only command prompts — Claude Code `msg` starting `approve `, Codex `app: codex` with no `id`; every other blocked prompt is focused, never answered blind. A new agent app needs a captured `program_status` fixture before it gets the same treatment.
- Test fixtures are literal bytes captured from the device or Rex — never recomputed by the code under test.
- macOS privacy: Input Monitoring is granted per signing identity; rebuilding with a different identity drops the grant.

## Testing on the device

- Live checks need the VibeKey plugged in; `tools/sniff.swift` shows what each control sends.
- Agent actions can be exercised without the device: start a throwaway `claude --permission-mode default` or `codex -a on-request -s read-only` in a Rex block, let it hit a prompt, run `VibeKey --agent approve`. Codex needs Enter sent separately after a paste.
- Commits follow the user's conventions: imperative subject, body explains why, no AI attribution trailers.
