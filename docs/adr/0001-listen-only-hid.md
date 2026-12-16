# 1. Read the VibeKey as a listen-only keyboard

Status: superseded by 0002

Date: 2026-12-15

## Context

The device (USB "AU05", VID `0xFFF1`, PID `0x00DD`) has two HID routes, documented in `PROTOCOL.md`:

- While Ulanzi Studio runs, buttons report only on a vendor interface, as 8-byte ECB-encrypted blocks; the app polls the device and injects keystrokes.
- Without Ulanzi Studio, the device types its stored key assignments as a standard keyboard (report 3).

Options considered:

1. Re-implement the vendor protocol — needs the cipher key from Ulanzi Studio and writes to the device.
2. Seize the keyboard interface — suppresses stray keys, needs Accessibility to re-post keys other apps rely on (the mic chord).
3. Read the keyboard interface without seizing it.

## Decision

Option 3. The app opens the keyboard interface with `kIOHIDOptionsTypeNone`, never sends to the device, and maps keys the device sends.
Key assignments that should do nothing outside this app are set once in Ulanzi Studio to inert keys (F13–F19).

## Consequences

- No cipher work, no device writes, only Input Monitoring permission.
- Keys the device sends also reach the focused app — controls owned by this app must be assigned inert keys.
- Changing an assignment needs Ulanzi Studio once; option 1 stays open if that becomes a burden.
