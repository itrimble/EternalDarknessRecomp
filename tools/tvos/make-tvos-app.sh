#!/bin/sh
# make-tvos-app.sh [OUT.app]
# A tvOS build of the recompilation: the game binary, its resources, the
# European disc, the recompiled DOL, settings, saves and the memory card, in a
# flat .app bundle. The HD texture pack is left out unless INCLUDE_TEXTURES=1
# (about 7 GB, and the Apple TV has 32 GB in total).
#
# Signing and installing are separate: SIGN_IDENTITY="Apple Development: ..."
# and a provisioning profile for the bundle id, e.g.
#   SIGN_IDENTITY="Apple Development: Ian Trimble (X6SA7HFNXJ)" \
#   PROFILE=~/Library/Developer/Xcode/UserData/Provisioning\ Profiles/x.mobileprovision \
#   ./tools/tvos/make-tvos-app.sh
# then: xcrun devicectl device install app --device <udid> "OUT.app"
set -e
SRC=$(cd "$(dirname "$0")/../.." && pwd)
ROOT=$(cd "$SRC/.." && pwd)
OUT=${1:-"$ROOT/dist-tvos/Eternal Darkness TV.app"}
BIN="$SRC/build-tvos/EternalDarkness.app/EternalDarkness"
ISO="$ROOT/disc/GEDP01.iso"
BUNDLE_ID=${BUNDLE_ID:-com.iantrimble.eternaldarkness}
MIN=18.0

[ -x "$BIN" ] || { echo "missing $BIN (build build-tvos first)" >&2; exit 1; }
[ -f "$ISO" ] || { echo "missing $ISO" >&2; exit 1; }
[ -f "$SRC/generated/main.dol" ] || { echo "missing generated/main.dol" >&2; exit 1; }

rm -rf "$OUT"
mkdir -p "$OUT/dump" "$OUT/generated"

cp "$BIN" "$OUT/EternalDarkness"

# The tvOS executable links SDL3 (an @rpath entry) from the build prefix.
# Bring every library it needs into the bundle and point it at
# @executable_path, so the app is self-contained: tvOS has no Homebrew.
rpaths=$(otool -l "$OUT/EternalDarkness" | awk '/LC_RPATH/{f=1} f&&/path /{print $2; f=0}')
otool -L "$OUT/EternalDarkness" | tail -n +2 | awk '{print $1}' | while read -r lib; do
    case "$lib" in
        /System/*|/usr/lib/*) continue ;;
    esac
    case "$lib" in
        @rpath/*)
            name=${lib#@rpath/}
            found=""
            for d in $rpaths /tmp/tvos-deps/prefix/lib /usr/local/lib; do
                if [ -f "$d/$name" ]; then found="$d/$name"; break; fi
            done
            [ -n "$found" ] || { echo "cannot resolve $lib" >&2; exit 1; }
            src="$found" ;;
        *) src="$lib" ;;
    esac
    base=$(basename "$src")
    cp "$src" "$OUT/$base"
    install_name_tool -change "$lib" "@executable_path/$base" "$OUT/EternalDarkness"
    install_name_tool -id "@rpath/$base" "$OUT/$base"
    echo "bundled $base"
done

# Read-only data, cloned so it shares blocks with the project copies.
cp -cR "$SRC/res" "$OUT/res"
cp -c "$SRC/generated/main.dol" "$OUT/generated/main.dol"
cp -c "$ISO" "$OUT/dump/GEDP01.iso"
if [ "${INCLUDE_TEXTURES:-0}" = "1" ]; then
    TEXDIR=${TEXTURES_DIR:-$SRC/textures}
    echo "copying the HD texture pack from $TEXDIR..."
    cp -cR "$TEXDIR" "$OUT/textures"
fi

# Settings, saves and the card. The app copies these into its container the
# first time it runs, and never overwrites what is already there.
cp "${SETTINGS_FILE:-$SRC/settings.ini}" "$OUT/settings.ini"
if [ -d "$SRC/saves" ]; then
    cp -cR "$SRC/saves" "$OUT/saves"
fi
if [ -f "$SRC/ed-GEDP01-slot-a.dolcard" ]; then
    cp -c "$SRC/ed-GEDP01-slot-a.dolcard" "$OUT/ed-GEDP01-slot-a.dolcard"
fi

# The layered tvOS icon (brand assets: a 400x240 image stack and the 1280x768
# App Store one) compiles to Assets.car with actool; the keys it needs go into
# the Info.plist below.
ICON_PLIST=""
if [ -d "$SRC/res/icon/tvos/Assets.xcassets" ]; then
    ICON_OUT=$(mktemp -d)
    xcrun actool "$SRC/res/icon/tvos/Assets.xcassets" --compile "$ICON_OUT" \
        --platform appletvos --target-device tv --minimum-deployment-target "$MIN" \
        --app-icon "App Icon & Top Shelf Image" \
        --output-partial-info-plist "$ICON_OUT/partial.plist" >/dev/null 2>&1 || true
    if [ -f "$ICON_OUT/Assets.car" ]; then
        cp "$ICON_OUT/Assets.car" "$OUT/Assets.car"
        ICON_PLIST="$ICON_OUT/partial.plist"
    else
        echo "warning: actool produced no Assets.car; no icon" >&2
    fi
fi

cat > "$OUT/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleDevelopmentRegion</key><string>en</string>
    <key>CFBundleDisplayName</key><string>Eternal Darkness</string>
    <key>CFBundleExecutable</key><string>EternalDarkness</string>
    <key>CFBundleIdentifier</key><string>$BUNDLE_ID</string>
    <key>CFBundleInfoDictionaryVersion</key><string>6.0</string>
    <key>CFBundleName</key><string>Eternal Darkness</string>
    <key>CFBundlePackageType</key><string>APPL</string>
    <key>CFBundleShortVersionString</key><string>0.1</string>
    <key>CFBundleVersion</key><string>1</string>
    <key>CFBundleSupportedPlatforms</key><array><string>AppleTVOS</string></array>
    <key>MinimumOSVersion</key><string>$MIN</string>
    <key>UIDeviceFamily</key><array><integer>3</integer></array>
    <key>UIRequiredDeviceCapabilities</key><array><string>metal</string></array>
    <key>UIUserInterfaceStyle</key><string>Dark</string>
    <key>LSRequiresIPhoneOS</key><true/>
    <key>CFBundleIcons</key>
    <dict>
        <key>CFBundlePrimaryIcon</key>
        <string>App Icon</string>
    </dict>
</dict>
</plist>
PLIST

# ImageMagick and copied files leave extended attributes, and codesign
# refuses a bundle that carries them.
xattr -cr "$OUT" 2>/dev/null || true

if [ -n "${PROFILE:-}" ]; then
    cp "$PROFILE" "$OUT/embedded.mobileprovision"
fi

if [ -n "${SIGN_IDENTITY:-}" ]; then
    ENT=$(mktemp)
    TEAM=${TEAM_ID:-CLDQBGZBDU}
    cat > "$ENT" <<ENTS
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>application-identifier</key><string>$TEAM.$BUNDLE_ID</string>
    <key>com.apple.developer.team-identifier</key><string>$TEAM</string>
    <key>get-task-allow</key><true/>
    <key>keychain-access-groups</key><array><string>$TEAM.*</string></array>
</dict>
</plist>
ENTS
    for dylib in "$OUT"/*.dylib; do
        [ -f "$dylib" ] && codesign --force --sign "$SIGN_IDENTITY" --timestamp=none "$dylib"
    done
    codesign --force --sign "$SIGN_IDENTITY" --entitlements "$ENT" --timestamp=none "$OUT"
    rm -f "$ENT"
    codesign --verify --strict "$OUT"
fi

echo "app: $OUT ($(du -sh "$OUT" | cut -f1))"
