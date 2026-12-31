# DESIGN.md — VibeKey

Direction for every VibeKey surface. Source: the app icon (`assets/icon/`), which depicts the device.

## Identity

- The device is the interface: screens show the VibeKey itself, and editing starts by clicking a control on it.
- Native macOS first: system fonts (SF Pro, SF Mono for key codes), system controls, grouped forms, standard spacing.

## Palette

| Role | Light | Dark | Use |
|---|---|---|---|
| Device body | white `#F4F5F7` → `#E2E4E9` | graphite `#3A3C40` → `#232427` | the drawn device only |
| Dial metal | brushed aluminium `#C9CCD1` → `#8E9298` | same | the dial |
| Signature ring | violet `#8B5CF6` → cyan `#38BDF8` | same | the dial ring only; brightens on live input |
| Approve | deep mint `#16845E` | mint `#34D399` | check glyph |
| Deny | deep coral `#C64444` | coral `#F87171` | X glyph |
| Accent | system accent colour | same | selection and primary button |

- The ring gradient is the single signature element; nothing else glows.
- Everything outside the drawn device uses system semantic colours.
- Check and X follow the pad finish to stay distinct from the key surface. Labels outside the pad follow the window appearance.

## Motion

- Motion only answers physical input: a pressed control sinks, the dial ring flashes in the turn direction. No idle loops.
- Respect Reduce Motion: replace movement with an opacity change.

## Copy

- Plain verbs ("Write to device", "Approve waiting agent"); states name the cause and the next action.
