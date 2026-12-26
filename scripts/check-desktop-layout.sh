#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
work=$(mktemp -d /tmp/mercury-desktop-layout-checks.XXXXXX)
trap 'rm -rf "$work"' EXIT
target_arch=$(uname -m)
xcrun swiftc -target "$target_arch-apple-macos26.0" -parse-as-library -swift-version 6 -default-isolation MainActor -enable-upcoming-feature InferIsolatedConformances -enable-upcoming-feature NonisolatedNonsendingByDefault -module-cache-path "$work/cache" \
  MercuryRadio/MercuryScrollbars.swift MercuryRadio/PanelControls.swift MercuryRadio/PandoraPanels.swift MercuryRadio/PandoraWindowChrome.swift MercuryRadio/DockingGeometry.swift \
  MercuryRadio/MacDesktop/*.swift MercuryRadio/ContentView.swift MercuryRadio/SongInfoView.swift MercuryRadio/StationsPanelView.swift MercuryRadio/AuthenticationView.swift \
  MercuryRadio/MercuryScripting.swift MercuryRadio/MercuryUpdater.swift MercuryRadio/MacPlaybackIntegration.swift MercuryRadio/MacFeatureSettings.swift MercuryRadio/LastFM.swift \
  MercuryRadio/AppPresence.swift MercuryRadio/AppearanceSettingsView.swift MercuryRadio/Player/MercuryTheme.swift \
  MercuryRadio/Services/RadioSession.swift MercuryRadio/Audio/AudioPlayback.swift MercuryRadio/Audio/AVPlayerPlayback.swift \
  MercuryRadio/Player/PlayerModel.swift MercuryRadio/Player/HistorySync.swift MercuryRadio/Pandora/PandoraClient.swift MercuryRadio/Pandora/PandoraCredentials.swift \
  Tests/RadioTestSupport.swift Tests/DesktopLayoutChecks.swift -o "$work/check-desktop-layout"
"$work/check-desktop-layout" "$@"
