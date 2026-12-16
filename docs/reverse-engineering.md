# Reverse-engineering notes

How `PROTOCOL.md` was derived, so it can be redone after a firmware or Ulanzi Studio update.
Everything here runs against your own device and your own installed copy of Ulanzi Studio.

## 1. Observe without the vendor app

- `tools/sniff.swift` prints every input report from all HID interfaces of the device. It sends nothing.
- Build: `swiftc -O tools/sniff.swift -o /tmp/sniff`. The terminal running it needs Input Monitoring for interface 2.
- With Ulanzi Studio quit, controls appear as report 3 on interface 2; with it running, only as `0x55` reports on interface 3.

## 2. Find the code that talks to the device

- `nm`/`llvm-objdump` on `Contents/MacOS/UlanziDeck` show a `hidapi` path (`HIDDevice::readLoop`) that only accepts 1024-byte `7c 7c` frames — the Ulanzi Deck, not the VibeKey.
- Running the app shows `SDK INIT version(2.0.55)` and `hidDeviceLinked … VendorID=65521` in its log: the VibeKey is driven by `Contents/Frameworks/Ulanzi_Studio.dylib`.
- That dylib exports `encrypt_data`, `decrypt_data`, `encode` (TEA) and `MessageHelper encodeMessage:` / `decodeMessage:`, which pass the key at `__DATA,__data` offset `0x748` relative to `0x4e000`.

## 3. Read the runtime key

The key is zeros on disk and filled in at runtime. On a throwaway copy of the app:

1. `ditto "/Applications/Ulanzi Studio.app" /tmp/UlanziCopy.app`
2. Re-sign the main binary ad hoc with `com.apple.security.get-task-allow` (`codesign --force --sign - --entitlements gta.plist …/MacOS/UlanziDeck`).
3. Launch the copy, let the device connect, attach `lldb -p <pid>`.
4. `image list -o -f Ulanzi_Studio.dylib` gives the load address; `memory read --size 1 --count 16 --format x <load>+0x4e748` gives the key.
5. Verify: TEA-encrypting an all-zero block must give `38 90 c4 99 a3 60 aa ad`.

## 4. Capture host writes

- `tools/iokitlog.c` interposes `IOHIDDeviceSetReport` and `IOHIDDeviceRegisterInputReportCallback` and logs raw reports.
- Build: `clang -dynamiclib -framework IOKit -framework CoreFoundation -o /tmp/iokitlog.dylib tools/iokitlog.c`.
- Run the copy with `HIDLOG_FILE=/tmp/iokit.txt DYLD_INSERT_LIBRARIES=/tmp/iokitlog.dylib /tmp/UlanziCopy.app/Contents/MacOS/UlanziDeck`.
- Change a binding in its UI; decrypt the log with `VendorProtocol.message(report:)`.
- The `set binding` and `commit` messages in `PROTOCOL.md` were confirmed byte-for-byte: `VibeKeyCoreTests.reproducesUlanziStudioReportsByteForByte` re-encrypts them and compares against these captures.

## 5. Write

- `VibeKey --bind <control> <keys>` sends `set binding` + `commit` and requires both acknowledgements.
- Quit Ulanzi Studio first: it re-pushes its own bindings while running.
