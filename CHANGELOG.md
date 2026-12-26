# Changelog

## 1.3.0 — Source release · 2026-12-25

- Adjusted the ambient background on Mac, iPhone, and iPad to keep controls
  readable with pale covers. The Mac mini-player uses the same adjustment.
- Aligned station creation on iPhone and iPad with Mac. Use **+** to find an
  artist, song, or genre and confirm the selection. List search filters existing stations.
- Added an adaptive cover, album colors, glass metadata, and playback progress
  on Apple TV and Apple Vision Pro. Updated the Mac song card for Liquid Glass.
- Made managed signing capabilities optional for source builds. Local playback
  and history work without a CloudKit container. See [build notes](docs/release-1.3.0.md).
- Added checks for unprovisioned builds with a saved iCloud preference.

- Moved the mini-player station name into its title bar and centered the artwork
  vertically below the toolbar, removing the duplicate station label.

- Set the Mac mini-player to a fixed 400 × 200 points, preserving artwork and playback-control alignment.

- Replaced the player options menu with main/mini-player, information, and volume
  controls in the title bar. Volume expands over the neighboring buttons;
  previous menu actions are available in the Mac menu bar. Removed the lower
  volume slider and card information button, keeping playback controls centered.

- Removed the Integrations tab from Mac Settings.

- Enlarged mini-player artwork and aligned its bottom edge with a tighter
  playback row on the right, with song information above the controls.

- Simplified the Mac reader to Artist and Lyrics, with Artist selected by default;
  removed the redundant Details tab.

- Kept the Mac song information reader transparent so opening lyrics, artist
  information preserves the window's ambient background.

- Simplified Mac Settings: removed automatic first-station details, renamed the
  window reset action, moved shortcuts to their own tab, and grouped app visibility,
  menu bar, and Dock controls under Appearance. Existing appearance choices are retained.

- Restored the Mac's artwork-derived ambient background across the whole window,
  including the sidebar and title bar, with the iPad's slow,
  drifting color pools and gentle color transitions between songs. Motion pauses
  when the window is hidden or occluded; Reduce Motion keeps the colors still,
  and increased contrast or Reduce Transparency uses a solid background.

- Added a dedicated Mac reading view for lyrics, artist biographies, and song
  details. It preserves sidebar navigation and playback controls, stays open
  across songs, and supports selectable lyrics, service attribution, missing
  lyrics and retry states. Use the info button or Command-I to switch views.

- Made the Mac main window a compact, fixed 640 × 680 points with a collapsible
  sidebar. Existing artwork sizing is preserved; old saved window sizes now
  restore at the fixed dimensions.

- Redesigned the Mac interface around one window with a collapsible
  Stations/History sidebar, visible search, inline song details, and persistent
  playback controls. Added a dedicated mini-player that preserves the main
  window’s browsing state. Native window controls provide standard close and minimize
  actions. The new layout preferences are separate from legacy panel frames.

- iPhone and iPad playback now follows the system volume for the current output.
  Adjust it with the hardware buttons or Control Center. Old app volume settings
  are ignored on iOS. Mac keeps its independent volume slider and saved preference.

- On iPhone and iPad, the selected station name has a dedicated row below the
  header buttons and can wrap to two lines.

- Fixed hard bands at the top and bottom of the iPad player by extending the
  artwork placeholder and playback shading through the window's safe areas.
  Playback shading continues beneath the open sidebar. When artwork is missing,
  the placeholder logo sits over the same ambient background as the sidebar.
- Added transient stream recovery: three delayed retries (2/5/10 seconds), a
  20-second no-progress buffering grace, and a 60-second recovery budget. Retries
  preserve the song position and cancel on Pause, Skip, station change, or shutdown.
  Ten seconds of stable progress restores the retry budget. Permanent errors
  still report promptly; system audio interruptions respect iOS's resume decision.

- Added Apple's native audio-output/AirPlay picker to the player header on
  iPhone and iPad. Controls stay visible while choosing an output. Google Cast was
  deferred; no Cast SDK or additional network-discovery permissions are included.

- Expanded the existing iCloud opt-in to sync listening activity: history plus
  last station and playing/paused intent. Startup checks the newest device choice
  with a five-second fallback, fetches fresh audio for a different station, and
  never switches active listening in response to a later cloud update. Local
  audio checkpoints, stream URLs, and queues remain on-device. Existing opt-ins
  are preserved; both devices need the update to exchange station selections.

- Added a circled information button to the song card on iPhone and iPad.
  It opens song details, lyrics, and artist information
  with a Done button. Use the main player to rate the current song.
  Removed the redundant CarPlay information button; CarPlay retains rating
  controls, and song lyrics remain on the phone/iPad/Mac.

- Replaced CarPlay's sort popup with a native scrollable list so all five sort
  options remain reachable on smaller car displays. Selecting an option returns
  to Stations; Back leaves the sort unchanged.

- CarPlay can restore a remembered Pandora login while the iPhone is locked after
  its first unlock since restart. Existing saved logins migrate on successful
  sign-in. Temporarily inaccessible Keychain items wait for unlock without
  consuming the startup attempt; saved playing/paused intent remains respected.

- Widened the native iPhone landscape tab bar and scaled its width with the
  system text size, bounded by the available screen width. Settings now hides
  both landscape and portrait tab navigation so the bar cannot cover the form.

- Native iPhone landscape tabs now place each icon beside its label. The regular
  portrait tab bar retains stacked icons/labels. iPad's panel switcher stays at
  the top in a dedicated row, with the list clipped below it to prevent overlap
  during scrolling or pull-down search.

- Made the shared iPhone/iPad ambient motion easier to see with slightly quicker
  drift, more distinct soft color pools, and a little more moving-light contrast.
  Reduce Motion and inactive-scene pausing remain supported at the same frame rate.

- Added Center alongside Left/Right for the iPhone landscape tab bar, preserving
  existing position preferences. Station, search-result, and song-history rows
  on iPhone now use a translucent system material over the ambient background.

- iPhone/iPad save a playback checkpoint when leaving the active scene without
  pausing background audio. Launch restoration honors saved playing/paused
  intent; expired cached streams resume the same station with a fresh playlist.

- Kept the iPhone/iPad song card and transport controls stationary during loading:
  loading text/spinner use the existing elapsed-time row, and metadata reserves
  consistent title/artist/album line space across loading and playback states.

- Player title, settings, and iPad panel toggle now share the same fading overlay
  as the transport controls, keeping the navigation-bar insets stable. Settings and browsing screens retain native navigation bars.
- Replaced the custom vertical rail/sidebar preference with horizontal native
  iPhone tabs. Portrait retains the system-managed tab bar. Landscape uses Apple's
  standalone UITabBar at the bottom right, with a Left/Center/Right position setting.
  Reserved control/scroll space keeps content accessible beneath the floating
  bar. Tab selection remains shared
  with station callbacks and native portrait navigation.

- All iPhone tabs now use the same album-color ambient background, including
  Stations and Song History. Transparent list/navigation backgrounds reveal the
  glow, and the palette follows new songs even while browsing another tab.

- iPhone now shares the iPad's uncropped full-canvas album artwork, moving
  album-color ambient light, separated playback/rating controls, and automatic
  or artwork-tap overlay hiding. Native bottom tabs provide Player, Stations,
  and Song History with independent navigation. Tabs stay available when player
  overlays hide; station selection/creation returns to Player. Removed the old
  separate iPhone player layout and duplicate station/history player buttons.

- Restricted iPad tap-to-hide to the fitted artwork. Sidebar touches, drags, and
  list deceleration hold auto-hide until interaction ends; scroll tracking now
  lives on the station, history, and song-detail scroll views.

- iPad side panels collapse smoothly when playback overlays hide, allowing the
  uncropped artwork to expand and center. Showing overlays restores the panel
  only if the user previously left it open; explicitly closed panels remain
  closed. Navigation and scroll state are retained. Collapse/expand slides from
  the selected edge, with a shorter transition for Reduce Motion. The panel uses the same
  regular glass treatment as the floating song information over album-color
  ambient light. Panel taps reset auto-hide; scrolling and the keyboard hold it.

- iPad playback overlays now fade after five seconds of inactivity during playback.
  Artwork taps still toggle them. Playback and rating actions restart the
  countdown. Auto-hide pauses while loading, paused, inactive, or using VoiceOver.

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
