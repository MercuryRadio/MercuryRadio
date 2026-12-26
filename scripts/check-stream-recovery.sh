#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
work=$(mktemp -d /tmp/mercury-stream-recovery.XXXXXX)
trap 'rm -rf "$work"' EXIT
xcrun swiftc -parse-as-library -swift-version 6 -default-isolation MainActor \
  -enable-upcoming-feature InferIsolatedConformances \
  -enable-upcoming-feature NonisolatedNonsendingByDefault -module-cache-path "$work/cache" \
  MercuryRadio/Pandora/PandoraClient.swift MercuryRadio/Audio/AudioPlayback.swift \
  MercuryRadio/Audio/AVPlayerPlayback.swift Tests/StreamRecoveryChecks.swift \
  -o "$work/check-stream-recovery"
"$work/check-stream-recovery"
