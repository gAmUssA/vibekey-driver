# 2. Write key bindings over the vendor protocol

Status: accepted, amended by [ADR 0004](0004-read-battery-from-menu-bar-app.md) for battery reads

Date: 2026-12-16

## Context

ADR 0001 kept the app listen-only and left key assignments to Ulanzi Studio.
That had two costs: Ulanzi Studio was still needed once per change, and its key picker maps F16/F17 to Insert/Home, so "inert" keys were not inert.
The vendor protocol is now decoded (`PROTOCOL.md`): TEA-encrypted `0x55` reports, a `set binding` message per control, and a `commit`.

Options considered:

1. Keep ADR 0001 and document Ulanzi Studio's key quirks.
2. Write bindings from VibeKey with a one-shot command, keeping the menu-bar app listen-only.
3. Drive the device in app mode (heartbeat polling + vendor events), replacing standard keys entirely.

## Decision

Option 2. `VibeKey --bind <control> <keys>` sends `set binding` + `commit` and requires the device to acknowledge each.
The menu-bar app stays listen-only on interface 2. The TEA key is committed in source.

## Consequences

- Ulanzi Studio is no longer needed at all; real HID F13–F24 can be bound.
- The app now writes to the device, but only when the user runs `--bind`; the write is refused while Ulanzi Studio runs.
- A firmware or SDK update could change the key or message layout; the captured-report tests and `docs/reverse-engineering.md` are the way to re-check.
- Option 3 stays available if app-mode features (LEDs, haptics, battery) are wanted later.
