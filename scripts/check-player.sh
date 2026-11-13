#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
work=$(mktemp -d /tmp/mercury-player-checks.XXXXXX)
trap 'rm -rf "$work"' EXIT
xcrun swiftc -parse-as-library -swift-version 6 -module-cache-path "$work/cache" \
  MercuryRadio/Pandora/PandoraClient.swift MercuryRadio/Pandora/PandoraCredentials.swift \
  MercuryRadio/Services/RadioSession.swift MercuryRadio/Audio/AudioPlayback.swift MercuryRadio/Audio/AVPlayerPlayback.swift \
  MercuryRadio/Player/PlayerModel.swift MercuryRadio/Player/HistorySync.swift Tests/RadioTestSupport.swift Tests/PlayerModelChecks.swift -o "$work/check-player"
"$work/check-player"
