#!/bin/sh
# Packs build/Filch.app (./build-app.sh makes it) into build/Filch.dmg: open it, drag Filch onto Applications.
# For trying the download on this Mac only. A Mac that isn't this one refuses it until the app is signed with a
# Developer ID and notarized, and the development signature it has now carries the developer's email address.
set -eu
cd "$(dirname "$0")"
codesign --verify --strict build/Filch.app
STAGE=$(mktemp -d); trap 'rm -rf "$STAGE"' EXIT
cp -R build/Filch.app "$STAGE/"
ln -s /Applications "$STAGE/Applications"
hdiutil create -quiet -ov -volname Filch -srcfolder "$STAGE" -format ULFO build/Filch.dmg
hdiutil verify -quiet build/Filch.dmg
echo "build/Filch.dmg $(du -h build/Filch.dmg | cut -f1)"
