#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
if [[ -z "${DEVELOPER_DIR:-}" && -d /Applications/Xcode.app ]]; then
    export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer
fi
dir="${AFTERPEAK_BUILD_DIR:-$PWD/build/Mac}"
app="$dir/Build/Products/Release/Afterpeak.app"
bin="$app/Contents/MacOS/Afterpeak"
# Stop only the copy this script previously launched from this build directory.
if [[ -f "$dir/run.pid" ]]; then
    pid=$(cat "$dir/run.pid")
    if [[ "$pid" =~ ^[0-9]+$ ]] && [[ "$(ps -p "$pid" -o comm= || true)" == "$bin" ]]; then
        kill -TERM "$pid"
    fi
fi
mkdir -p "$dir"
xcodebuild -project Afterpeak.xcodeproj -scheme Afterpeak -configuration Release \
    -destination "platform=macOS,arch=$(uname -m)" -derivedDataPath "$dir" build
if [[ "${1:-}" == --build-only ]]; then exit 0; fi
if [[ "${1:-}" == --debug ]]; then exec lldb -- "$bin"; fi
open -n "$app"
for ((i=0; i<30; i++)); do
    pid=$(ps -axo pid=,comm= | awk -v path="$bin" '{id=$1;sub(/^ *[0-9]+ +/,"");if ($0==path)print id}' | tail -1)
    if [[ -n "$pid" ]]; then break; fi
    sleep 0.15
done
if [[ -z "$pid" ]]; then echo "Launch failed" >&2; exit 1; fi
echo "$pid" > "$dir/run.pid"
case "${1:-run}" in
    --verify) sleep 1; ps -p "$pid" -o pid=,comm= ;;
    --logs|--telemetry) /usr/bin/log stream --level info --style compact --predicate "processID == $pid" ;;
esac
