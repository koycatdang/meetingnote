#!/bin/bash
# Makes a release in dist/: signed app in a DMG, updates from earlier versions, and the signed list that installed copies
# read. Uploads nothing; ends by printing the command that does.
set -euo pipefail
cd "$(dirname "$0")"
. ./release.conf
: "${DIST:=dist}"
: "${PREFIX:=https://github.com/$REPO/releases/download/v$VERSION/}"
NOTES="releases/$VERSION.md"
fail() { echo "STOP: $1" >&2; exit 1; }
if [ -z "${LOCAL_FEED:-}" ]; then
  [ -z "$(git status --porcelain)" ] || fail "commit your changes first, so that the release can be made again"
  [ -f "$NOTES" ] || fail "write what is new in $NOTES"
  [ "$SIGN_ID" != "-" ] || fail "a release needs a certificate"
fi
mkdir -p "$DIST"
DMG="$DIST/MeetingNote-$VERSION.dmg"
[ ! -e "$DMG" ] || fail "$DMG is already there: raise VERSION and BUILD in release.conf"
if [ -f "$DIST/appcast.xml" ]; then
  last=$(grep -oE '<sparkle:version>[0-9]+' "$DIST/appcast.xml" | grep -oE '[0-9]+' | sort -n | tail -1)
  [ "$BUILD" -gt "${last:-0}" ] || fail "BUILD must be above $last"
fi

STAGE=$(mktemp -d); trap 'rm -rf "$STAGE"' EXIT
./build.sh "$STAGE/MeetingNote.app"
APPLE=; [[ "$SIGN_ID" == "Developer ID"* ]] && APPLE=1
if [ -n "$APPLE" ]; then     # credentials saved once with: xcrun notarytool store-credentials meetingnote
  ditto -c -k --keepParent "$STAGE/MeetingNote.app" "$STAGE/app.zip"
  xcrun notarytool submit "$STAGE/app.zip" --keychain-profile meetingnote --wait
  xcrun stapler staple "$STAGE/MeetingNote.app"; rm "$STAGE/app.zip"
fi
ln -s /Applications "$STAGE/Applications"
[ -n "$APPLE" ] || cp assets/first-open.txt "$STAGE/Đọc trước khi mở.txt"
hdiutil create -volname "MeetingNote $VERSION" -srcfolder "$STAGE" -fs HFS+ -format ULFO -ov -quiet "$DMG"
if [ -n "$APPLE" ]; then
  codesign --timestamp --sign "$SIGN_ID" "$DMG"
  xcrun notarytool submit "$DMG" --keychain-profile meetingnote --wait
  xcrun stapler staple "$DMG"
fi
[ ! -f "$NOTES" ] || cp "$NOTES" "$DIST/MeetingNote-$VERSION.md"
vendor/Sparkle/bin/generate_appcast --account meetingnote --maximum-versions 1 --maximum-deltas 3 --embed-release-notes \
  --download-url-prefix "$PREFIX" "$DIST"
(cd "$DIST" && shasum -a 256 "MeetingNote-$VERSION.dmg" | tee "MeetingNote-$VERSION.dmg.sha256")
echo; echo "Ready in $DIST/. Try the DMG, then publish with:"
echo "GH_TOKEN=\$(gh auth token --user ${REPO%%/*}) gh release create v$VERSION --repo $REPO --title \"MeetingNote $VERSION\" --notes-file $NOTES $DMG $DMG.sha256 $DIST/appcast.xml \$(ls $DIST/*$BUILD-*.delta 2>/dev/null)"
