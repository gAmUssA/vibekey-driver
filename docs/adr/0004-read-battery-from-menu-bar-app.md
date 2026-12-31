# 4. Let the menu-bar app ask the pad for its battery level

Status: accepted

Date: 2026-12-31

## Context

[ADR 0002](0002-write-bindings-over-vendor-protocol.md) kept the menu-bar app listen-only and expected battery to need app mode. Captures show otherwise: the pad answers a battery request in standalone mode, and its controls keep typing their stored keys.

Options considered:

1. Listen for status notices only. Nothing is sent, but notices are rare and the level could stay blank for a whole session.
2. Send the battery request when the pad is known to be awake.
3. Switch to app mode, with a constant heartbeat and vendor events in place of keys.

## Decision

Option 2. `BatteryMonitor` sends one fixed message, `01 01 02 01`, on connect and after a key press when the last reading is over five minutes old. Unanswered requests are at least five seconds apart. It also uses any status notice that arrives.

While the level is unknown, **Check Battery** can request the same reading after the user wakes the pad. It observes the same five-second limit. The button resets after a timeout without sending another request.

VibeKey does not poll. A sleeping pad ignores the request and polling could keep it awake. Interface 2 stays listen-only. Messages that change the pad still go through `DeviceWriter`, on a user action.

## Consequences

- The app is no longer silent on interface 3, but it still changes no setting without a user action.
- The level is blank until the pad first answers, and can be stale while it sleeps.
- Reading other values, such as the sleep timer, fits this pattern. Changing them needs a new decision.
