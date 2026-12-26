#!/bin/bash
set -euo pipefail

case "${1:-}" in
    ""|--build-only) config=Release ;;
    --debug) config=Debug ;;
    *) echo "Usage: ./script/build_and_run.sh [--build-only | --debug]" >&2; exit 2 ;;
esac

cd "$(dirname "$0")/.."
if [[ -z "${DEVELOPER_DIR:-}" && -d /Applications/Xcode.app ]]; then
    export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer
fi
dir="${AFTERPEAK_BUILD_DIR:-$PWD/build/Mac}"
app="$dir/Build/Products/$config/Afterpeak.app"
xcodebuild -project Afterpeak.xcodeproj -scheme Afterpeak -configuration "$config" \
    -destination "platform=macOS,arch=$(uname -m)" -derivedDataPath "$dir" build
codesign --verify --strict "$app"
case "${1:-}" in
    --build-only) printf '%s\n' "$app" ;;
    --debug) exec xcrun lldb -- "$app/Contents/MacOS/Afterpeak" ;;
    *) open -n "$app" ;;
esac
