#!/bin/zsh
set -euo pipefail
cd "${0:A:h}/.."
mkdir -p build/module-cache
xcrun swift -module-cache-path "$PWD/build/module-cache" Assets/generate-icon.swift "$PWD/Assets/AppIcon.png"
icon_staging=$(mktemp -d /private/tmp/evnia-icon.XXXXXX)
trap 'rm -rf "$icon_staging"' EXIT
mkdir -p "$icon_staging/AppIcon.iconset"
for icon_size in 16 32 128 256 512; do
    sips -z "$icon_size" "$icon_size" Assets/AppIcon.png --out "$icon_staging/AppIcon.iconset/icon_${icon_size}x${icon_size}.png" >/dev/null
    retina_size=$((icon_size * 2))
    sips -z "$retina_size" "$retina_size" Assets/AppIcon.png --out "$icon_staging/AppIcon.iconset/icon_${icon_size}x${icon_size}@2x.png" >/dev/null
done
iconutil -c icns "$icon_staging/AppIcon.iconset" -o Assets/AppIcon.icns
cp "$icon_staging/AppIcon.iconset/icon_256x256.png" Assets/AppIcon-preview.png
