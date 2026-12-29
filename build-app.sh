#!/bin/sh
# Builds build/Filch.app for this Mac, then: open build/Filch.app
# Signed with this Mac's "Apple Development" certificate if there is one (keeps Keychain access across
# rebuilds), else ad-hoc.
# RELEASE=1: for everybody. Apple silicon and Intel, signed with the Developer ID, in build/release so that it leaves the
# app you use alone. Then RELEASE=1 ./make-dmg.sh.
set -eu
cd "$(dirname "$0")"

APP=build/Filch.app CERT="Apple Development" FOR="" STAMP=""
if [ "${RELEASE:-}" ]; then
  APP=build/release/Filch.app CERT="Developer ID Application" FOR="--arch arm64 --arch x86_64" STAMP=--timestamp
  [ -z "$(git status --porcelain)" ] || { echo "commit first: a release has to match a commit" >&2; exit 1; }
fi
SIGN_ID=$(security find-identity -v -p codesigning 2>/dev/null | awk -F'"' -v cert="$CERT" '$2 ~ cert { print $2; exit }')
[ "$SIGN_ID" ] || [ -z "${RELEASE:-}" ] || { echo "no \"$CERT\" certificate in the Keychain" >&2; exit 1; }
SIGN_ID=${SIGN_ID:--}

swift build -c release --product Filch $FOR
mkdir -p build
ICON_SRC=design/icons/receipt-mask-icon-square.png
if [ ! build/AppIcon.icns -nt "$ICON_SRC" ]; then
  swift tools/make-icon.swift "$ICON_SRC" build/AppIcon-1024.png
  rm -rf build/AppIcon.iconset && mkdir build/AppIcon.iconset
  for s in 16 32 128 256 512; do
    sips -z $s $s build/AppIcon-1024.png --out build/AppIcon.iconset/icon_${s}x${s}.png >/dev/null
    sips -z $((s*2)) $((s*2)) build/AppIcon-1024.png --out build/AppIcon.iconset/icon_${s}x${s}@2x.png >/dev/null
  done
  iconutil -c icns build/AppIcon.iconset -o build/AppIcon.icns
fi

rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$(swift build -c release $FOR --show-bin-path)/Filch" "$APP/Contents/MacOS/Filch"
cp build/AppIcon.icns "$APP/Contents/Resources/"

cat > "$APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleDevelopmentRegion</key><string>en</string>
  <key>CFBundleName</key><string>Filch</string>
  <key>CFBundleIdentifier</key><string>com.yucesoymert.filch</string>
  <key>CFBundleExecutable</key><string>Filch</string>
  <key>CFBundleIconFile</key><string>AppIcon</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>0.1.0</string>
  <key>CFBundleVersion</key><string>$(git rev-list --count HEAD 2>/dev/null || echo 1)</string>
  <key>LSMinimumSystemVersion</key><string>14.0</string>
  <key>LSUIElement</key><true/>
  <key>NSHighResolutionCapable</key><true/>
  <key>NSHumanReadableCopyright</key><string>MIT License</string>
</dict>
</plist>
PLIST

# Ledgers from before the sandbox: macOS moves the folder into Filch's container on the first launch. Only through
# `open` or Finder: started straight from a shell, the move is denied and Filch opens with an empty ledger.
cat > "$APP/Contents/Resources/container-migration.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict><key>Move</key><array><string>${ApplicationSupport}/Filch</string></array></dict></plist>
PLIST

codesign --force --sign "$SIGN_ID" $STAMP --options runtime --entitlements Filch.entitlements "$APP"
codesign --verify --strict "$APP"
codesign -d --entitlements - "$APP" 2>/dev/null | grep -q app-sandbox || { echo "not sandboxed" >&2; exit 1; }
echo "built $APP (signed with: $SIGN_ID)"
