#!/bin/bash
# Builds a separate, offline-only UI fixture app. Open the printed path to review.
set -euo pipefail
cd "$(dirname "$0")/.."
work=/tmp/MercuryUIPreview
mkdir -p "$work/Mercury Radio UI Preview.app/Contents/MacOS"
target_arch=$(uname -m)
xcrun swiftc -target "$target_arch-apple-macos26.0" -parse-as-library -swift-version 6 -default-isolation MainActor -enable-upcoming-feature InferIsolatedConformances -enable-upcoming-feature NonisolatedNonsendingByDefault -module-cache-path "$work/cache" \
  MercuryRadio/MercuryScrollbars.swift MercuryRadio/PanelControls.swift MercuryRadio/PandoraPanels.swift MercuryRadio/PandoraWindowChrome.swift MercuryRadio/DockingGeometry.swift \
  MercuryRadio/MacDesktop/*.swift MercuryRadio/ContentView.swift MercuryRadio/SongInfoView.swift MercuryRadio/StationsPanelView.swift MercuryRadio/AuthenticationView.swift \
  MercuryRadio/MercuryScripting.swift MercuryRadio/MercuryUpdater.swift MercuryRadio/MacPlaybackIntegration.swift MercuryRadio/MacFeatureSettings.swift MercuryRadio/LastFM.swift \
  MercuryRadio/AppPresence.swift MercuryRadio/AppearanceSettingsView.swift MercuryRadio/Player/MercuryTheme.swift \
  MercuryRadio/Services/RadioSession.swift MercuryRadio/Audio/AudioPlayback.swift MercuryRadio/Audio/AVPlayerPlayback.swift \
  MercuryRadio/Player/PlayerModel.swift MercuryRadio/Player/HistorySync.swift MercuryRadio/Pandora/PandoraClient.swift MercuryRadio/Pandora/PandoraCredentials.swift \
  Tests/RadioTestSupport.swift Tests/UIPreviewApp.swift -o "$work/Mercury Radio UI Preview.app/Contents/MacOS/MercuryUIPreview"
cat > "$work/Mercury Radio UI Preview.app/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?><!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd"><plist version="1.0"><dict>
<key>CFBundleExecutable</key><string>MercuryUIPreview</string>
<key>CFBundleIdentifier</key><string>app.mercuryradio.MercuryUIPreview</string>
<key>CFBundleName</key><string>Mercury Radio UI Preview</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>LSMinimumSystemVersion</key><string>26.0</string>
</dict></plist>
PLIST
printf '%s\n' "$work/Mercury Radio UI Preview.app"
