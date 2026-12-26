#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
setdir=build/Afterpeak.iconset
mkdir -p "$setdir"
swiftc -O script/Icon.swift -o build/Icon
build/Icon build/Icon.png
for n in 16 32 128 256 512; do
  sips -z "$n" "$n" build/Icon.png --out "$setdir/icon_${n}x${n}.png" >/dev/null
  sips -z "$((2*n))" "$((2*n))" build/Icon.png --out "$setdir/icon_${n}x${n}@2x.png" >/dev/null
done
iconutil -c icns "$setdir" -o Afterpeak/Resources/Afterpeak.icns
