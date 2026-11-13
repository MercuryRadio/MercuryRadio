# Changelog

## Unreleased

## 1.2.0 — 2026-11-13

- Tapping the iPad artwork toggles playback overlays and the player toolbar with
  a fade. Hidden controls cannot receive taps or accessibility focus.
- Added subtle, slowly moving album-color ambient light around uncropped iPad
  artwork. Palette sampling happens once per loaded cover; Reduce Motion uses a
  still background and animation pauses while the scene is inactive.

- Reworked the iPad player around full-canvas, aspect-fit album artwork with
  native Liquid Glass playback controls, song info, progress, and volume overlaid.
  Portrait/landscape layouts retain the complete cover with letterboxing where
  needed, and keep rating controls separated. iPhone presentation is unchanged.

- Enlarged iPad playback/rating icons and touch targets. Thumbs down and thumbs
  up now flank the central play/pause and skip controls with wider separation.

- Removed the duplicate song-history button from the iPad main player; history
  remains in the side panel. The iPhone history button remains available.

- Removed the redundant CarPlay Stations “Now Playing” button; the system
  album-art shortcut remains available.

- Fixed CarPlay cold-launch navigation: populate the first screen before showing
  it, wait for successful root presentation, serialize later transitions, and
  handle template errors rather than allowing CarPlay to raise an exception.
  Connection tickets discard callbacks from detached displays. Car startup now
  shares saved-login initialization with the phone and defers Keychain reads
  until protected data is available.
- Matched iPad panel navigation-bar, tab-strip, and list backgrounds using one
  adaptive system color instead of combining translucent and opaque materials.

- iPad station search is hidden until pulling down and appears inside the list
  below the Stations/Song History tabs. Cancel or completing station creation
  hides it again. iPhone retains its navigation-drawer search.

- Added one iPad side panel with Stations/Song History tabs and a remembered
  left/right position setting. The player stays beside the panel in wide windows;
  narrow windows open the same panel as a sheet. Shared station-management and
  song-detail controls remain available, and iPhone navigation stays unchanged.

- iOS station removal now uses a centered confirmation alert. After adding a
  station, the station list returns to the main player when that station begins
  playing; a failed or still-loading stream does not trigger navigation.

- Added pull-down artist/song search to the iOS station list, with actions to
  create Pandora stations and immediately select/start them after creation. Added
  swipe/context-menu removal with account-wide deletion confirmation; QuickMix
  cannot be deleted. Search is debounced and ignores canceled/stale results.

- iOS now attempts sign-in once at launch when a complete saved Pandora login
  is available in Keychain. Cancellation, failure, and sign-out return to manual
  sign-in without automatic retry loops; active sign-ins are not replaced.

- Replaced undocumented Mac lock/screensaver events with supported NSWorkspace
  display-sleep and user-switch notifications. Renamed the optional settings,
  kept new triggers off by default, and retained guarded automatic resume.
- Replaced private System Settings pane URLs with supported application launching
  and visible directions to Appearance or Notifications, with launch-error handling.

- Audited Mac controls and integrations for OS-update-sensitive dependencies.
  Scrollbar replacement now lets NSScrollView establish target/action instead
  of copying old framework callbacks. Expanded runtime checks cover scrollbars
  and both volume-slider sizes.

- Fixed a Mac launch crash in the green compact-window button. Replaced its
  copied private AppKit zoom cell with public button handling and custom drawing.

- Removed baked perimeter highlights and masks from flattened Mac/iOS/CarPlay
  app-icon artwork. The in-app logo also has no rim; system icon treatments
  remain system-drawn. Bitmap assets now render directly from shared artwork.

- Added explicit 120/180-pixel CarPlay icons in an iOS icon catalog. iOS uses
  rendered Mercury artwork because the layered Icon Composer build omitted
  CarPlay renditions; native Mac icons retain their layered appearance.

- Enabled the existing Mercury app icon for iPhone and iPad builds, including
  CarPlay, which previously displayed the generic app placeholder.

- Fit complete CarPlay station covers inside fixed square thumbnails, preserving
  aspect ratio with transparent padding so every station row stays full-height.
  Artwork is neither cropped nor stretched.

- Changed CarPlay station sorting to a modal popup instead of a separate page,
  marking the current choice and providing Cancel without changing the order.

- Added station cover thumbnails to the CarPlay station list, with the Mercury
  silhouette while loading or when artwork is unavailable. Loads are cached,
  limited to four at a time, and canceled on disconnect/account changes.

- Fixed stale album covers after changing to a song with missing artwork. CarPlay
  and system Now Playing now explicitly receive the Mercury placeholder, and
  artwork loads are scoped to the playback occurrence. iPhone/Mac artwork views
  reset their loader on URL changes and render the placeholder directly for nil.

- Added station sorting on iPhone and CarPlay using the Mac’s five sort modes.
  The chosen order is remembered locally and shared by iPhone/CarPlay screens.

- Enabled the approved CarPlay audio entitlement for Debug and Release iOS builds,
  retaining the shared iCloud history container.

- Labeled Pandora’s mix as “QuickMix (Shuffle Stations)” and added a Show QuickMix
  setting on Mac and iPhone, on by default. Hiding it filters station lists and
  compact selection without deleting it or interrupting playback.

- Unified missing/loading artwork on iPhone and Mac with a two-tone gray
  silhouette of Mercury Radio's winged musical note, including station and
  song-history thumbnails.

- Moved mobile audio-session configuration, activation, and deactivation off the
  main thread to avoid Xcode hang-risk warnings on station changes. Avoids
  redundant category configuration; late activations cannot restart a paused,
  replaced, or cleared track.

- Added optional private iCloud song-history sync, off by default on each device,
  in Mac and iPhone settings. Merges the latest 500 playback occurrences per
  Pandora account, preserves repeated songs, and resolves feedback by update
  time. Cloud failures do not block playback or local history. Includes shared
  CloudKit entitlements; container provisioning and two-device validation are
  required before release.

- Fixed a playback crash when MediaPlayer requests lock-screen artwork on a
  background queue. The artwork handler no longer inherits main-actor isolation.
- Matched the iPhone player to the Mac layout: centered artwork, left-aligned
  metadata, progress, grouped navigation/transport/rating controls, and volume.

- Moved AccentColor into the shared asset catalog so all Apple destinations
  can resolve the configured accent color without an Xcode warning.

- The iPhone/iPad app now opens on Main Player, with Stations and Song Info
  buttons that push separate pages with native back navigation. Selecting a
  station returns to the player; Song Info opens recent song history, then
  individual details with lyrics, artist information, and history feedback.
  The player also shows album metadata and elapsed/total playback time.

- Added initial iOS CarPlay station browsing and Now Playing integration, sharing
  one player with the phone and publishing system media metadata/commands.
  iOS builds include the approved audio entitlement. Cold-launch behavior and
  controls still require validation in an actual vehicle.

- Centered the Mac sign-in heading with the Mercury Radio name and a smaller
  Pandora sign-in subtitle. Added the Mercury logo above the name on Mac and
  the shared Apple sign-in interface.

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
