# Changelog

## 1.1.0 — 2026-10-27

### Added

- Native windowed visionOS destination using the shared Apple SwiftUI interface,
  including playback audio-session handling and volume controls.
- This changelog, linked from the README.

### Changed

- Consolidated the separate Mac, iOS/iPadOS, and tvOS targets into one
  `MercuryRadio` target and scheme, also supporting visionOS.
- Unified the bundle identifier and app version across supported destinations.
  The Mac identity and interface remain unchanged; earlier suffixed iOS/tvOS
  development installations remain separate and are not migrated.
- Kept Mac-only sources, resources, entitlements, and Sparkle linking scoped to
  macOS through platform filters and conditional build settings.
- Renamed the local project folder and GitHub repository to
  `MercuryRadio/MercuryRadio` and updated the remote and clone instructions.
- Updated the README with platform status, build instructions, Hermes fork
  attribution, and personal/educational-use, account-responsibility, and
  liability disclaimers, including a link to Pandora's Terms of Use.
- Updated architecture/versioning notes and the manual build workflow for the
  single target and four platform families; added startup/window checks to CI.

### Fixed

- Restored the standalone Mac window-check script's missing source dependencies.

### Validation and limitations

- Target consolidation passed signed Mac Debug and unsigned iOS/iPadOS, tvOS,
  and visionOS simulator builds, 770 regression checks, and muted audio probes.
- The Mac interface and integration sources are unchanged. Non-Mac interfaces
  remain initial implementations requiring physical-device testing and polish.
- watchOS remains a planned separate companion target.

## 1.0.0 — 2026-10-26

Initial independent MercuryRadio baseline (`d8e8294`).

- Native Mac player with Player, Stations, and Song Info windows; history,
  station management, keyboard/media controls, and optional Mac integrations.
- Initial iOS/iPadOS and tvOS interfaces sharing the Swift Pandora service.
- Independent MercuryRadio bundle/Keychain identity, MIT licensing, and retained
  Hermes and other third-party attribution; bundled Pandora logos removed.
- Thumbs-up/down toggles, including history-based undo after immediate
  thumbs-down skipping, plus explicit audio and media-integration shutdown.
- Offline regression checks, muted audio probes, documentation, and manual CI.
