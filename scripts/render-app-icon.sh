#!/bin/bash
# Export actual macOS materials through Apple's Icon Composer renderer.
set -euo pipefail
cd "$(dirname "$0")/.."
icon_developer_dir=$(xcode-select -p)
icon_tool="$icon_developer_dir/../Applications/Icon Composer.app/Contents/Executables/ictool"
if [[ ! -x "$icon_tool" ]]; then
  printf '%s\n' 'Icon Composer is required inside the selected Xcode installation.' >&2
  exit 1
fi
icon_root=$(pwd -P)
mkdir -p docs/design
for appearance in Default Dark ClearLight ClearDark TintedLight TintedDark; do
  icon_name=$(printf '%s' "$appearance" | tr '[:upper:]' '[:lower:]')
  "$icon_tool" "$icon_root/MercuryRadio/AppIcon.icon/" --export-image \
    --output-file "$icon_root/docs/design/mercury-$icon_name.png" \
    --platform macOS --rendition "$appearance" --width 512 --height 512 --scale 1 > /tmp/mercury-icon-render.log 2>&1
done
for icon_size in 16 32 64; do
  "$icon_tool" "$icon_root/MercuryRadio/AppIcon.icon/" --export-image \
    --output-file "$icon_root/docs/design/mercury-$icon_size.png" \
    --platform macOS --rendition Default --width "$icon_size" --height "$icon_size" --scale 1 > /tmp/mercury-icon-render.log 2>&1
done
# Export bundled bitmap artwork directly from the vector source. Icon Composer
# previews include a rendered perimeter that must not be baked into app assets.
icon_generator=$(mktemp -d "${TMPDIR:-/tmp}/mercury-icon-generator.XXXXXX")
trap 'rm -rf "$icon_generator"' EXIT
xcrun swiftc -parse-as-library scripts/generate-app-icon.swift MercuryRadio/Player/MercuryTheme.swift \
  -o "$icon_generator/generate-app-icon"
"$icon_generator/generate-app-icon" "$icon_root/MercuryRadio/Assets.xcassets/AppIcon.appiconset"
printf '%s\n' 'Rendered native previews and border-free bundled icon artwork.'
