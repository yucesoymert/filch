#!/bin/sh
# Packs build/Filch.app (./build-app.sh makes it) into build/Filch.dmg: open it, drag Filch onto Applications.
# That one is for trying the download on this Mac only: other Macs refuse it, and its development signature carries
# the developer's email address.
# RELEASE=1: the one to hand out, build/release/Filch.dmg, from RELEASE=1 ./build-app.sh. Signed, and checked by Apple
# (notarized). That needs the sign-in saved once: xcrun notarytool store-credentials filch --apple-id … --team-id …
set -eu
cd "$(dirname "$0")"
DIR=build${RELEASE:+/release}; DMG=$DIR/Filch.dmg
codesign --verify --strict "$DIR/Filch.app"
STAGE=$(mktemp -d); trap 'rm -rf "$STAGE"' EXIT
cp -R "$DIR/Filch.app" "$STAGE/"
ln -s /Applications "$STAGE/Applications"
hdiutil create -quiet -ov -volname Filch -srcfolder "$STAGE" -format ULFO "$DMG"
if [ "${RELEASE:-}" ]; then
  codesign --sign "Developer ID Application" --timestamp "$DMG"
  xcrun notarytool submit "$DMG" --keychain-profile filch --wait
  xcrun stapler staple "$DMG" # fails if Apple said no: xcrun notarytool log <id> --keychain-profile filch
  spctl --assess --type open --context context:primary-signature -v "$DMG" # what a Mac that downloaded it will say
fi
hdiutil verify -quiet "$DMG"
echo "$DMG $(du -h "$DMG" | cut -f1), SHA-256 $(shasum -a 256 "$DMG" | cut -d' ' -f1)"
