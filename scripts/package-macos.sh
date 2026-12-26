#!/bin/bash
# Sign a copy. Only an explicit --notarize submits an archive to Apple.
set -euo pipefail

root="$(cd "$(dirname "$0")/.." && pwd)"
app="${1:?Usage: scripts/package-macos.sh /path/to/CH93 Shot.app [--notarize profile]}"
app="$(cd "$app" && pwd)"
cd "$root"
: "${SIGN_IDENTITY:?Set SIGN_IDENTITY to your Developer ID Application identity}"
profile=""
if [[ $# -gt 1 ]]; then
  if [[ $# != 3 || "$2" != "--notarize" || -z "$3" ]]; then
    echo "Expected --notarize followed by a Keychain profile" >&2
    exit 2
  fi
  profile="$3"
fi

plist="$app/Contents/Info.plist"
[[ "$(plutil -extract CFBundleIdentifier raw -o - "$plist")" == 'com.coreyhall.ch93shot' ]] || exit 1
version="$(plutil -extract CFBundleShortVersionString raw -o - "$plist")"
[[ "$version" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]] || exit 1
[[ -s "$app/Contents/Resources/AppIcon.icns" && -s "$app/Contents/Resources/Notices.txt" ]] || exit 1
if [[ -n "$(find "$app" -iname 'Sparkle.framework' -print -quit)" ]] || plutil -extract SUFeedURL raw -o - "$plist" >/dev/null 2>&1; then
  echo "Unexpected embedded updater in $app" >&2
  exit 1
fi
for binary in "$app/Contents/MacOS/CH93Shot" "$app/Contents/Helpers/ch93shot"; do
  [[ -x "$binary" ]]
  archs="$(lipo -archs "$binary")"
  for arch in arm64 x86_64; do
    if [[ " $archs " != *" $arch "* ]]; then
      echo "Missing $arch slice in $binary" >&2
      exit 1
    fi
  done
done
bash scripts/check-runtime-weak-imports.sh "$app"

mkdir -p build/packages
work="$(mktemp -d "$root/build/packages/stage.XXXXXXXX")"
trap 'rm -rf "$work"' EXIT
copy="$work/CH93 Shot.app"
ditto "$app" "$copy"
codesign --force --timestamp --options runtime --sign "$SIGN_IDENTITY" "$copy/Contents/Helpers/ch93shot"
codesign --force --timestamp --options runtime --sign "$SIGN_IDENTITY" \
  --entitlements CH93Shot/CH93Shot.entitlements "$copy"
codesign --verify --strict --deep --verbose=2 "$copy"
for target in "$copy" "$copy/Contents/Helpers/ch93shot"; do
  identity="$(codesign -dv --verbose=4 "$target" 2>&1)"
  grep -q '^Authority=Developer ID Application:' <<< "$identity"
  grep -q 'flags=.*runtime' <<< "$identity"
  grep -q '^Timestamp=' <<< "$identity"
done

suffix=signed
if [[ -n "$profile" ]]; then
  ditto -c -k --keepParent "$copy" "$work/submission.zip"
  xcrun notarytool submit "$work/submission.zip" --keychain-profile "$profile" --wait
  xcrun stapler staple "$copy"
  xcrun stapler validate "$copy"
  spctl --assess --type execute --verbose=2 "$copy"
  suffix=notarized
fi
archive="CH93-Shot-$version-universal-$suffix.zip"
ditto -c -k --keepParent "$copy" "$work/$archive"
ditto -x -k "$work/$archive" "$work/test"
codesign --verify --strict --deep "$work/test/CH93 Shot.app"
if [[ -n "$profile" ]]; then
  xcrun stapler validate "$work/test/CH93 Shot.app"
fi
mv "$work/$archive" "build/packages/$archive"
cd build/packages
shasum -a 256 "$archive" | tee "$archive.sha256"
