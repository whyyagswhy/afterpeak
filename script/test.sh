#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
if [[ -z "${DEVELOPER_DIR:-}" && -d /Applications/Xcode.app ]]; then
  export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer
fi
xcodebuild -project Afterpeak.xcodeproj -scheme Afterpeak -destination 'platform=macOS,arch='"$(uname -m)" -derivedDataPath "$PWD/build/Test" -configuration Debug build-for-testing "$@"
xcrun xctest "$PWD/build/Test/Build/Products/Debug/AfterpeakTests.xctest"
