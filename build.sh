#!/bin/bash
# Builds and signs MeetingNote.app (Apple silicon, macOS 15+). Needs Rust and the Xcode command line tools.
# Usage: build.sh [output.app]. Settings: release.conf, or the environment. SIGN_ID=- signs without a certificate.
set -euo pipefail
cd "$(dirname "$0")"
. ./release.conf
shasum -a 256 -c --quiet models.sha256
(cd vendor/tinyasr && cargo build --release --offline --features c-api 2>&1 | grep -E "^error|Finished" )
APP=${1:-MeetingNote.app}
rm -rf "$APP"; mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources/models" "$APP/Contents/Frameworks"
cp app/Info.plist "$APP/Contents/"
set_plist() { plutil -replace "$1" -string "$2" "$APP/Contents/Info.plist"; }
set_plist CFBundleIdentifier "$BUNDLE_ID"
set_plist CFBundleShortVersionString "$VERSION"
set_plist CFBundleVersion "$BUILD"
set_plist SUFeedURL "$FEED"
set_plist SUPublicEDKey "$UPDATE_KEY"
set_plist MNSupportURL "https://github.com/$REPO/issues/new"
# for trying updates from a server on this Mac: never in a release
if [ -n "${LOCAL_FEED:-}" ]; then plutil -insert NSAppTransportSecurity -json '{"NSAllowsLocalNetworking":true}' "$APP/Contents/Info.plist"; fi
cp models/* "$APP/Contents/Resources/models/"
cp -R app/en.lproj app/vi.lproj "$APP/Contents/Resources/"
cp assets/AppIcon.icns assets/Licenses.txt "$APP/Contents/Resources/"
ditto vendor/Sparkle/Sparkle.framework "$APP/Contents/Frameworks/Sparkle.framework"
S="$APP/Contents/Frameworks/Sparkle.framework"
rm -rf "$S/XPCServices" "$S/Versions/B/XPCServices"      # only sandboxed apps use them
swiftc -O -swift-version 5 -target arm64-apple-macosx15.0 -parse-as-library app/*.swift \
  -import-objc-header app/bridge.h -Ivendor/tinyasr/include -Lvendor/tinyasr/target/release -ltinyasr \
  -Fvendor/Sparkle -framework Sparkle -Xlinker -rpath -Xlinker @executable_path/../Frameworks -o "$APP/Contents/MacOS/MeetingNote"

ENT=$(mktemp); trap 'rm -f "$ENT"' EXIT
cp app/MeetingNote.entitlements "$ENT"
STAMP=--timestamp
if [[ "$SIGN_ID" != "Developer ID"* ]]; then
  # without an Apple team the system cannot tell that the bundled Sparkle is ours
  plutil -insert 'com\.apple\.security\.cs\.disable-library-validation' -bool true "$ENT"
  STAMP=--timestamp=none
fi
sign() {
  local out; out=$(codesign --force --options runtime $STAMP --sign "$SIGN_ID" "$@" 2>&1) || { echo "$out"; exit 1; }
}
sign "$S/Versions/B/Autoupdate"
sign "$S/Versions/B/Updater.app"
sign "$S"
sign --entitlements "$ENT" "$APP"
codesign --verify --deep --strict "$APP"
echo "OK: $APP $VERSION ($BUILD), signed by $SIGN_ID"
