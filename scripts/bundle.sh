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

# Builds the app icon into Resources: an Icon Composer Assets.car showing the white device in Light Mode
# and the black one in Dark Mode, plus AppIcon.icns for older macOS. Toolchains whose actool cannot
# compile .icon files (before Xcode 26) get the black icon only.
make_icon_resources() {
    local root="$1" resources="$2"
    local work="$root/build/icon-work"
    rm -rf "$work"
    mkdir -p "$work/AppIcon.icon/Assets" "$work/out"
    cp "$root/assets/icon/icon.json" "$work/AppIcon.icon/icon.json"
    swift "$root/scripts/make_icon.swift" --full-bleed \
        "$root/assets/icon/source.jpg" "$work/AppIcon.icon/Assets/dark.png"
    swift "$root/scripts/make_icon.swift" --full-bleed \
        "$root/assets/icon/source-white.jpg" "$work/AppIcon.icon/Assets/light.png" "$root/assets/icon/source.jpg"

    if xcrun actool "$work/AppIcon.icon" --compile "$work/out" --platform macosx \
        --minimum-deployment-target 14.0 --app-icon AppIcon \
        --output-partial-info-plist "$work/out/partial.plist" >"$work/actool.log" 2>&1 \
        && [[ -f "$work/out/Assets.car" && -f "$work/out/AppIcon.icns" ]]; then
        cp "$work/out/Assets.car" "$work/out/AppIcon.icns" "$resources/"
    else
        echo "bundle.sh: actool could not build the light/dark icon (needs Xcode 26+); using the black icon only" >&2
        sed 's/^/  actool: /' "$work/actool.log" >&2
        swift "$root/scripts/make_icon.swift" "$root/assets/icon/source.jpg" "$work/icon1024.png"
        mkdir "$work/AppIcon.iconset"
        local size
        for size in 16 32 128 256 512; do
            sips -z "$size" "$size" "$work/icon1024.png" --out "$work/AppIcon.iconset/icon_${size}x${size}.png" >/dev/null
            sips -z $((size * 2)) $((size * 2)) "$work/icon1024.png" \
                --out "$work/AppIcon.iconset/icon_${size}x${size}@2x.png" >/dev/null
        done
        iconutil -c icns "$work/AppIcon.iconset" -o "$resources/AppIcon.icns"
    fi
    rm -rf "$work"
}

main() {
    local root app
    root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
    app="$root/build/VibeKey.app"

    swift build -c release --package-path "$root" --product VibeKey

    rm -rf "$app"
    mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
    make_icon_resources "$root" "$app/Contents/Resources"
    mkdir -p "$app/Contents/Resources/DJI"
    cp "$root"/assets/dji/{Mini,Mic2,Mic3}-{Rest,Down}.png "$app/Contents/Resources/DJI/"
    cp "$root/THIRD_PARTY_NOTICES.txt" "$app/Contents/Resources/"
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
    <key>CFBundleIconName</key><string>AppIcon</string>
    <key>CFBundlePackageType</key><string>APPL</string>
    <key>CFBundleShortVersionString</key><string>0.10.0</string>
    <key>CFBundleVersion</key><string>10</string>
    <key>NSBluetoothAlwaysUsageDescription</key>
    <string>VibeKey listens for Link taps on your paired DJI Mic 2 to trigger shortcuts you choose.</string>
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
