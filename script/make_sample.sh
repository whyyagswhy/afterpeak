#!/bin/bash
# This script replaces Bloom.mp4. A normal build uses the file already in the repo.
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p build
swiftc -O script/Bloom.swift -o build/Bloom
build/Bloom | ffmpeg -nostdin -y -loglevel error -f rawvideo -pix_fmt rgb24 -s 960x600 -r 60 -i - -c:v libx264 -threads 3 -crf 10 -pix_fmt yuv420p -movflags +faststart Afterpeak/Resources/Bloom.mp4
