#!/bin/bash
# Test the public installer, including spaces, refusal to overwrite and cleanup.
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p build
root=$(mktemp -d "$PWD/build/installer.XXXXXXXX")
trap 'rm -rf "$root"' EXIT
dest="$root/Local Applications"
app="$dest/Afterpeak.app"
./script/install.sh "$dest"
codesign --verify --deep --strict "$app"
plist="$app/Contents/Info.plist"
plutil -lint "$plist"
test "$(plutil -extract CFBundleIdentifier raw "$plist")" = studio.afterpeak.mac
test "$(plutil -extract LSMinimumSystemVersion raw "$plist")" = 14.0
test -x "$app/Contents/MacOS/Afterpeak"
for resource in Afterpeak.icns Bloom.mp4 Surface.txt; do
    cmp "Afterpeak/Resources/$resource" "$app/Contents/Resources/$resource"
done
before=$(shasum -a 256 "$app/Contents/MacOS/Afterpeak")
if ./script/install.sh "$dest" >"$root/retry.log" 2>&1; then
    echo "A second install should have stopped." >&2
    exit 1
fi
grep -q 'Already exists' "$root/retry.log"
test "$before" = "$(shasum -a 256 "$app/Contents/MacOS/Afterpeak")"
test -z "$(find "$dest" -name '.afterpeak.*' -print -quit)"
echo "Install, bundle contents and collision handling passed."
