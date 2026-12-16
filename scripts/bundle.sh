#!/usr/bin/env bash
# Builds VibeKey.app into build/ from the SwiftPM release binary and code-signs it.
# Usage: scripts/bundle.sh            Exit: 0 on success, non-zero if the build or signing fails.
# Signs with $SIGN_IDENTITY, else the first "Apple Development" identity in the keychain, else ad hoc.
# A real identity keeps macOS privacy grants across rebuilds; ad-hoc signing may ask for them again.
set -euo pipefail

signing_identity() {
    if [[ -n "${SIGN_IDENTITY:-}" ]]; then
        echo "$SIGN_IDENTITY"
        return 0
    fi
    local identities
    if ! identities=$(security find-identity -p codesigning -v); then
        echo "bundle.sh: could not list signing identities; signing ad hoc" >&2
        echo "-"
        return 0
    fi
    local name
    name=$(sed -nE 's/^ *[0-9]+\) [0-9A-F]+ "(Apple Development: [^"]+)"$/\1/p' <<<"$identities" | head -n 1)
    echo "${name:--}"
}

# Renders assets/icon/source.jpg into an .icns with every size macOS asks for.
make_icns() {
    local root="$1" out="$2"
    local work="$root/build/icon-work"
    rm -rf "$work"
    mkdir -p "$work"
    swift "$root/scripts/make_icon.swift" "$root/assets/icon/source.jpg" "$work/icon1024.png"
    mkdir "$work/AppIcon.iconset"
    local size
    for size in 16 32 128 256 512; do
        sips -z "$size" "$size" "$work/icon1024.png" --out "$work/AppIcon.iconset/icon_${size}x${size}.png" >/dev/null
        sips -z $((size * 2)) $((size * 2)) "$work/icon1024.png" \
            --out "$work/AppIcon.iconset/icon_${size}x${size}@2x.png" >/dev/null
    done
    iconutil -c icns "$work/AppIcon.iconset" -o "$out"
    rm -rf "$work"
}

main() {
    local root app
    root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
    app="$root/build/VibeKey.app"

    swift build -c release --package-path "$root" --product VibeKey

    rm -rf "$app"
    mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
    make_icns "$root" "$app/Contents/Resources/AppIcon.icns"
    cp "$root/.build/release/VibeKey" "$app/Contents/MacOS/VibeKey"
    cat >"$app/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleIdentifier</key><string>dev.vibekey.driver</string>
    <key>CFBundleName</key><string>VibeKey</string>
    <key>CFBundleExecutable</key><string>VibeKey</string>
    <key>CFBundleIconFile</key><string>AppIcon</string>
    <key>CFBundlePackageType</key><string>APPL</string>
    <key>CFBundleShortVersionString</key><string>0.2.0</string>
    <key>CFBundleVersion</key><string>2</string>
    <key>LSMinimumSystemVersion</key><string>14.0</string>
    <key>LSUIElement</key><true/>
</dict>
</plist>
PLIST
    codesign --force --sign "$(signing_identity)" "$app"
    echo "$app"
}

if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
    main "$@"
fi
