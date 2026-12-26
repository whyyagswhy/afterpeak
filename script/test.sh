#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
if [[ -z "${DEVELOPER_DIR:-}" && -d /Applications/Xcode.app ]]; then
    export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer
fi

core=false
if [[ "${1:-}" == --core ]]; then
    core=true
    shift
fi

dir="$PWD/build/Test"
xcodebuild -project Afterpeak.xcodeproj -scheme Afterpeak \
    -destination "platform=macOS,arch=$(uname -m)" -derivedDataPath "$dir" \
    -configuration Debug build-for-testing "$@"

bundle="$dir/Build/Products/Debug/AfterpeakTests.xctest"
if $core; then
    # The hosted VM can build Metal code but has no guaranteed Metal device.
    selection=AfterpeakTests.AreaTests,AfterpeakTests.InteractionTests,AfterpeakTests.SurveyTests,AfterpeakTests.TimelineTests
    xcrun xctest -XCTest "$selection" "$bundle" 2>&1 | tee "$dir/core.log"
    # Some XCTest versions return success for a misspelled test selector.
    for suite in Area Interaction Survey Timeline; do
        grep -Fq "Test Suite '${suite}Tests' passed" "$dir/core.log"
    done
else
    xcrun xctest "$bundle"
fi
