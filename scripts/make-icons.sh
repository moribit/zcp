#!/bin/sh
set -eu
cd "$(dirname "$0")/.."
icon_tmp=$(mktemp -d)
trap 'rm -rf "$icon_tmp"' EXIT HUP INT TERM
mkdir "$icon_tmp/AppIcon.iconset"
for size in 16 32 128 256 512; do
    sips -z "$size" "$size" resources/logo.png --out "$icon_tmp/AppIcon.iconset/icon_${size}x${size}.png" >/dev/null
    double=$((size * 2))
    sips -z "$double" "$double" resources/logo.png --out "$icon_tmp/AppIcon.iconset/icon_${size}x${size}@2x.png" >/dev/null
done
iconutil -c icns "$icon_tmp/AppIcon.iconset" -o resources/AppIcon.icns
sips -z 128 128 resources/logo.png --out resources/logo-128.png >/dev/null
for size in 16 32 48 256; do
    sips -z "$size" "$size" resources/logo.png --out "$icon_tmp/windows-$size.png" >/dev/null
done
zig run tools/pack_ico.zig -- "$icon_tmp/windows-16.png" "$icon_tmp/windows-32.png" "$icon_tmp/windows-48.png" "$icon_tmp/windows-256.png" resources/zcp.ico
