#!/bin/bash
# Record device/process routing metadata, never microphone or playback audio.
set -euo pipefail
cd "$(dirname "$0")/.."
work=$(mktemp -d /tmp/mercury-audio-routing.XXXXXX)
trap 'rm -rf "$work"' EXIT
xcrun swiftc -module-cache-path "$work/cache" scripts/AudioRouteDiagnostics.swift -o "$work/diagnose-audio"
"$work/diagnose-audio" "${1:-120}"
