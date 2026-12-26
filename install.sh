#!/bin/bash
set -euo pipefail

if [[ $# != 1 || ! -f "$1" ]]; then
  echo "Usage: ./install.sh /path/to/CH93-Shot-universal-notarized.zip" >&2
  exit 2
fi
work="$(mktemp -d "${TMPDIR:-/tmp}/ch93shot.XXXXXXXX")"
trap 'rm -rf "$work"' EXIT
ditto -x -k "$1" "$work"
app="$work/CH93 Shot.app"
target="/Applications/CH93 Shot.app"
[[ -d "$app" && ! -L "$app" ]]
codesign --verify --deep --strict --verbose=2 -R='anchor apple generic and identifier "com.coreyhall.ch93shot" and certificate leaf[subject.OU] = "2ZRKGY79A9"' "$app"
xcrun stapler validate "$app"
spctl --assess --type execute --verbose=2 "$app"
if [[ -e "$target" || -L "$target" ]]; then
  echo "Keep a backup of your current app and use Finder to replace it after quitting CH93 Shot." >&2
  exit 1
fi
mv -n "$app" "$target"
[[ ! -e "$app" ]]
codesign --verify --deep --strict "$target"
echo "Installed $target"
