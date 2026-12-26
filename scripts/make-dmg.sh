#!/bin/sh
# Builds the finished (release) app and packs it into dist/ as a DMG.
#
#     sh scripts/make-dmg.sh
set -eu
cd "$(dirname "$0")/.."

NAME="Teleprompter Recorder"
BUILT=build/release/Build/Products/Release/TeleprompterRecorder.app

xcodebuild -project TeleprompterRecorder.xcodeproj -scheme TeleprompterRecorder \
    -configuration Release -destination 'platform=macOS,arch=arm64' \
    -derivedDataPath build/release -quiet \
    CODE_SIGN_INJECT_BASE_ENTITLEMENTS=NO clean build
codesign --verify --deep --strict "$BUILT"

VERSION=$(plutil -extract CFBundleShortVersionString raw "$BUILT/Contents/Info.plist")
DMG="dist/TeleprompterRecorder-$VERSION.dmg"

STAGE=$(mktemp -d)
trap 'rm -rf "$STAGE"' EXIT
ditto "$BUILT" "$STAGE/$NAME.app"
# Drag the app onto this to install it.
ln -s /Applications "$STAGE/Applications"

mkdir -p dist
hdiutil create -volname "$NAME" -srcfolder "$STAGE" -ov -format UDZO -quiet "$DMG"
hdiutil verify -quiet "$DMG"
echo "Made $DMG"
