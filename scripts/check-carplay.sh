#!/bin/bash
# Requires an already booted iPhone simulator. Uses fake audio/API; no CarPlay approval needed.
set -euo pipefail
cd "$(dirname "$0")/.."
work=$(mktemp -d /tmp/mercury-carplay-checks.XXXXXX)
trap 'rm -rf "$work"' EXIT
sdk=$(xcrun --sdk iphonesimulator --show-sdk-path)
target_arch=$(uname -m)
xcrun --sdk iphonesimulator swiftc -sdk "$sdk" -target "$target_arch-apple-ios26.0-simulator" \
  -parse-as-library -swift-version 6 -default-isolation MainActor \
  -enable-upcoming-feature InferIsolatedConformances \
  -enable-upcoming-feature MemberImportVisibility \
  -enable-upcoming-feature NonisolatedNonsendingByDefault -module-cache-path "$work/cache" \
  MercuryRadio/Pandora/PandoraClient.swift MercuryRadio/Pandora/PandoraCredentials.swift \
  MercuryRadio/Services/RadioSession.swift MercuryRadio/Player/PlayerModel.swift MercuryRadio/Player/HistorySync.swift MercuryRadio/Player/MercuryTheme.swift \
  MercuryRadio/Audio/AudioPlayback.swift MercuryRadio/Audio/AVPlayerPlayback.swift \
  AppleApp/MercuryCarPlay.swift Tests/RadioTestSupport.swift Tests/CarPlayChecks.swift \
  -o "$work/check-carplay"
xcrun simctl spawn "${1:-booted}" "$work/check-carplay"
