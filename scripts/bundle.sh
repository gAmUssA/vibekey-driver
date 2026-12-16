#!/usr/bin/env bash
# Builds VibeKey.app into build/ from the SwiftPM release binary and signs it ad hoc.
# Usage: scripts/bundle.sh            Exit: 0 on success, non-zero if the build or signing fails.
# Ad-hoc signing changes the code identity on each build, so macOS may ask for permissions again.
set -euo pipefail

main() {
    local root app
    root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
    app="$root/build/VibeKey.app"

    swift build -c release --package-path "$root" --product VibeKey

    rm -rf "$app"
    mkdir -p "$app/Contents/MacOS"
    cp "$root/.build/release/VibeKey" "$app/Contents/MacOS/VibeKey"
    cat >"$app/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleIdentifier</key><string>dev.vibekey.driver</string>
    <key>CFBundleName</key><string>VibeKey</string>
    <key>CFBundleExecutable</key><string>VibeKey</string>
    <key>CFBundlePackageType</key><string>APPL</string>
    <key>CFBundleShortVersionString</key><string>0.1.0</string>
    <key>CFBundleVersion</key><string>1</string>
    <key>LSMinimumSystemVersion</key><string>14.0</string>
    <key>LSUIElement</key><true/>
</dict>
</plist>
PLIST
    codesign --force --sign - "$app"
    echo "$app"
}

if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
    main "$@"
fi
