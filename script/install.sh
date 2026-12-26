#!/bin/bash
# Compile on this Mac with Apple's Command Line Tools or Xcode.
set -euo pipefail
usage() {
    echo "Usage: ./script/install.sh [directory]"
    echo "Build Afterpeak.app in the given directory (default ~/Applications)."
    echo "Existing copies are kept. No administrator access is needed."
}
case "${1:-}" in
    -h|--help) usage; exit 0 ;;
    -*) usage >&2; exit 2 ;;
esac
if (( $# > 1 )) || [[ $# == 1 && -z "$1" ]]; then usage >&2; exit 2; fi
dest="${1:-$HOME/Applications}"
if ! /usr/bin/xcode-select -p >/dev/null 2>&1 || ! /usr/bin/xcrun --sdk macosx --find swiftc >/dev/null 2>&1; then
    echo "Install Apple's Command Line Tools with xcode-select --install, then run this script again." >&2
    exit 1
fi
mkdir -p "$dest"
dest=$(cd "$dest" && pwd -P)
target="$dest/Afterpeak.app"
if [[ -e "$target" || -L "$target" ]]; then
    echo "Already exists: $target" >&2
    echo "Move the existing copy first or choose a different directory." >&2
    exit 1
fi
stage=$(mktemp -d "$dest/.afterpeak.XXXXXXXX")
trap 'rm -rf "$stage"' EXIT
cd "$(dirname "$0")/.."

# The checked-in XcodeGen specification also holds the bundle settings.
setting() {
    awk -v key="$1:" '$1 == key { gsub(/"/, "", $2); print $2; exit }' project.yml
}
arch=$(uname -m)
minimum=$(setting macOS)
version=$(setting MARKETING_VERSION)
app="$stage/Afterpeak.app"
contents="$app/Contents"
mkdir -p "$contents/MacOS" "$contents/Resources"
echo "Building Afterpeak $version for ${arch}..."
xcrun --sdk macosx swiftc -O -whole-module-optimization -swift-version 5 \
    -target "$arch-apple-macosx$minimum" -parse-as-library -module-name Afterpeak \
    -framework AppIntents Afterpeak/*/*.swift -o "$contents/MacOS/Afterpeak"

cp Afterpeak/Resources/{Afterpeak.icns,Bloom.mp4,Surface.txt} "$contents/Resources/"
plist="$contents/Info.plist"
cp Afterpeak/Info.plist "$plist"
plutil -replace CFBundleExecutable -string Afterpeak "$plist"
plutil -replace CFBundleIdentifier -string "$(setting PRODUCT_BUNDLE_IDENTIFIER)" "$plist"
plutil -replace CFBundleShortVersionString -string "$version" "$plist"
plutil -replace CFBundleVersion -string "$(setting CURRENT_PROJECT_VERSION)" "$plist"
plutil -replace LSMinimumSystemVersion -string "$minimum" "$plist"
plutil -lint -s "$plist"
codesign --force --sign - --options runtime --timestamp=none "$app"
codesign --verify --strict "$app"

# Reserve the destination exclusively, even if another build just finished.
mkdir "$target"
if ! mv "$contents" "$target/"; then
    rmdir "$target" 2>/dev/null || true
    exit 1
fi
echo "Built $target"
