#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
work=$(mktemp -d /tmp/mercury-panel-window-checks.XXXXXX)
trap 'rm -rf "$work"' EXIT
target_arch=$(uname -m)
xcrun swiftc -target "$target_arch-apple-macos26.0" -parse-as-library -module-cache-path "$work/cache" MercuryRadio/PandoraWindowChrome.swift MercuryRadio/DockingGeometry.swift Tests/PanelWindowChecks.swift -o "$work/check-panel-windows"
"$work/check-panel-windows"
