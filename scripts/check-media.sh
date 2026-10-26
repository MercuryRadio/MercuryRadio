#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
work=$(mktemp -d /tmp/mercury-media-checks.XXXXXX)
trap 'rm -rf "$work"' EXIT
xcrun swiftc -parse-as-library -module-cache-path "$work/cache" MercuryRadio/Pandora/PandoraClient.swift MercuryRadio/Audio/AudioPlayback.swift MercuryRadio/Audio/AVPlayerPlayback.swift Tests/MediaChecks.swift -o "$work/check-media"
"$work/check-media" "$@"
