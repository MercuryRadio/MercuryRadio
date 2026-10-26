#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
work=$(mktemp -d /tmp/mercury-stations-checks.XXXXXX)
trap 'rm -rf "$work"' EXIT
xcrun swiftc -module-cache-path "$work/cache" MercuryRadio/DockingGeometry.swift Tests/StationsDockingChecks.swift -o "$work/check-stations"
"$work/check-stations"
