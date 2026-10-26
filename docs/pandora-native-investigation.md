# Native Pandora implementation

The user requested direct Pandora authentication and streaming without a running Hermes process, plus an original modern/vector default appearance. Mercury Radio now contains a Swift JSON v5 client and native AVPlayer radio playback. The former AppleScript bridge, polling, automation entitlement, Hermes launch action, and Apple-event usage description were removed. The app now uses an original native/vector player and a snapping Stations companion; the later skinning and general media-player experiments have been removed.

## Evidence

Target: `/Applications/Hermes-Pandora.app/Contents/MacOS/Hermes`, x86_64 Mach-O, SHA-256 `b1ef8e8b09b82f8fb7ee370b1b147e6c74a532ad4c75991be7026863d7aaf3f8`. REA used the installed Hopper provider. Complete returned evidence is retained in `pandora-native-rea-evidence.json`.

| Observation | REA evidence |
| --- | --- |
| `-[Pandora doPartnerLogin:]` builds a JSON partner request and explicitly disables payload encryption for that call. | `ev_22660c1ca082572ab75f462cd252fa1bde040c828ff355f947db7a302cc011dc` |
| Partner callback stores IDs/tokens, decrypts syncTime, and parses decimal server time after a four-byte prefix. | `ev_3620f85c707ef0b0568c7d101ae8a3348ee96e5c8d214c693c8139a2254aba5a` |
| `-[Pandora fetchPlaylistForStation:]` sends stationToken through the authenticated playlist method. | `ev_ef222480bfaff3d0d665ee59ba04481c6f0bf112ddac833a6c25fb4ac77b958f` |
| `-[Pandora sendRequest:]` builds query auth fields, serializes JSON, conditionally encrypts it, and posts it. | `ev_367ac088addb032021a29bd70afca79e48c55921618c44d65b5e80f985558e0d` |

These are static binary observations. Hopper pseudocode is a provider representation, not original source, and its public API does not provide complete body ranges or a complete Objective-C call graph. Static analysis does not prove current service availability or account authorization.

Ordinary source inspection covered `Hermes_Repo/Sources/Pandora/{Pandora,PandoraDevice,Crypt}.m`, and `ImportedSources/blowfish/blowfish.c`. The source establishes user login fields, server sync arithmetic, station/playlist/feedback methods, quality map selection, and zero padding without an additional block for aligned plaintext. CommonCrypto supplies the cipher in Mercury Radio; the old C cipher and legacy frameworks were not copied. The Hermes MIT license is bundled for the adapted protocol implementation.

The independent reference checkout is [HermesApp/Hermes](https://github.com/HermesApp/Hermes) at commit `78f8bf498e09411299b31a994f3c9fbb3bb4d3b4`. It is excluded from the Mercury Radio repository and is not needed to build or run Mercury Radio.

## Implementation decisions

- Android client profile and API version 5, partner login then encrypted user login. User tokens and synchronization are captured in the client, rather than sharing Hermes state.
- HTTPS-only API and media. Legacy HTTP media addresses are upgraded to HTTPS while preserving their host/path/query. Unsupported URL schemes and embedded credentials are rejected. Authentication-bearing requests cannot follow redirects.
- URLSession uses an ephemeral configuration without persistent response cache/cookies. Raw network errors and service messages are replaced with fixed messages to avoid surfacing token-bearing URLs. The app requests network-client sandbox access.
- Optional credentials are saved in Keychain only after a successful login. Tokens are held in memory; logout invalidates pending authentication responses and clears tokens and saved credentials. Session expiry asks for a new login instead of retrying credentials indefinitely.
- AVPlayer handles Pandora radio playback. Track completion advances through the current batch, then fetches another playlist. Cached batches older than 15 minutes are discarded. Station changes and sign-out cancel pending work; late responses cannot replace playback in the new state.
- The default UI is original SwiftUI vector artwork and controls. No image generation service, raster skin, embedded browser, or third-party playback process is required.

## Verification

- Xcode Debug build passed with code signing disabled; the native login form and modern player were inspected through the app UI.
- 34 offline protocol checks passed using dummy accounts and an injected transport. They include a standard Blowfish ECB vector, padding, synchronization, encrypted request fields, quality fallback, feedback, URL validation, error handling, and an in-flight logout race.
- A live HTTPS partner request made with curl returned HTTP 200 / `stat: ok`; its server syncTime was checked using the native decryption code. No real user login was sent.
- Direct URLSession probes from the tool host failed, including a control request to example.com. The Pandora probe reported `NSURLErrorDomain -1200` / stream `-9816`, and the credential-free control timed out. Capping TLS to 1.2 did not resolve it and that experiment was reverted. Certificate validation, default TLS negotiation, and HTTPS-only requests remain in place. The tool-host native networking result is unresolved and does not establish that the service is unavailable.
- Live authenticated user login, account station retrieval, and Pandora audio playback still require an account test through the Mercury Radio login form. The unsigned UI check does not establish signed-app Keychain or sandbox behavior.

## Follow-up: connection recovery and security prompts

On the follow-up investigation, the existing native URLSession implementation completed Pandora partner login and sync decryption without TLS or DNS changes. Control requests to example.com and Pandora also succeeded. The earlier transport failure therefore did not reproduce consistently.

The user subsequently reported an unattended “Application Modification” dialog that they accepted after returning to the computer. Little Snitch is installed. Its documentation uses “Accept Modification” for application identity mismatches and describes connection blocking for modified applications. The user could not confirm which application displayed the dialog, so a pending security prompt is a strong explanation, not a proven attribution. No firewall settings were changed by the agent. Rebuilding unsigned development binaries can change their identity; keep an eye on local security prompts during development and retry login after handling them.

REA/Hopper comparison of `+[URLConnection connectionForRequest:completionHandler:]` at `0x10002966d` confirms that Hermes builds an HTTP/1.1 CFHTTPMessage and uses CFReadStream, rather than URLSession. Evidence `ev_fbe601b24a113087ca12d747d6367feada5f9df6722a9c0d2ecc8a7096dcd33b` is retained in `pandora-transport-rea-evidence.json`. Hermes source contains custom SSL settings; Mercury Radio retains standard URLSession certificate and hostname validation and does not copy those settings. No hard-coded IP address, TLS downgrade, or trust override was added.

Mercury Radio now reconnects once using a fresh ephemeral URLSession for eligible login/read requests after a transient timeout, dropped connection, DNS failure, or TLS peer close without notification (`-9816`). Certificate-validation errors, unknown TLS failures, cancellations, HTTP/API failures, and feedback submissions are not replayed. Cancellation is checked before reconnecting, and a second failure is returned to the user. Each transfer has a 15-second resource limit and a 12-second request timeout; recovery cannot wait indefinitely for an unattended prompt. The error message now points to pending firewall/application-modification prompts as well as connectivity.

Verification: 45 offline protocol/recovery checks passed; the live native partner handshake and syncTime decryption passed. The separate muted AVPlayer HTTPS probe passed against Webamp’s public audio fixture: the item reached readyToPlay and its playback clock advanced. The initial media probe timed out inside the tool sandbox; initializing AppKit and running outside that sandbox with access to macOS media services succeeded. This verifies the native media path, not an authenticated Pandora stream. Real account login, station retrieval, and Pandora-specific stream authorization still require the user's account; no user credentials were accessed or sent during this investigation.

## Pandora-only refocus (2026-10-18)

The initial refocus combined playback and stations in one window. The current MVP separates Stations into a snapping companion; see [Pandora MVP design](pandora-mvp-design.md). Local-file playback, skin imports/renderers, MAKI, converters, equalizers, plugin contracts and the detachable workspace were removed. The URLSession protocol client and Keychain login flow are retained. A temporary snapshot was created during the refocus; temporary files are not durable recovery artifacts. Git commit `d1d4129` retains the earlier modular checkpoint. Old skin/workspace preferences are ignored; saved Pandora credentials are left intact.

The refocus passes 47 offline protocol checks and a Debug build. Manual UI checks cover the one-window layout, playback/feedback availability while signed out, station sort menu, volume, and login form cancellation. Live authenticated playback remains a user account test.

## Recently played station investigation (2026-10-20)

Mercury uses the legacy JSON v5 `user.getStationList` endpoint, not Pandora's newer web/GraphQL collection API. Its station model currently reads `stationToken`, `stationName`, and `dateCreated.time`. Creation date is not listening history.

The [legacy protocol research](https://6xq.net/pandora-apidoc/json/stations/) documents optional art, seed, recommendation and explanation fields, but no last-played timestamp or recent-play ordering. The [Pithos implementation](https://github.com/pithos/pithos/blob/master/pithos/pandora/pandora.py) requests `returnAllStations`; [pydora](https://github.com/mcrute/pydora/blob/master/pandora/client.py) requests station art. Neither implementation inspected exposes station listening-history metadata. This is evidence about known legacy API support, not proof that undocumented fields cannot exist.

The initial live probe stalled during saved-credential lookup. After the user handled an authentication dialog, the metadata-only retry succeeded using the existing saved Pandora login. No playlist was requested and no audio was started. Only field names and counts were printed; no credentials, tokens, station names/IDs or raw replies were saved.

Live result on 2026-10-20:

- The baseline `user.getStationList` response returned 74 stations. Its result keys were `checksum` and `stations`.
- Station fields included `dateCreated`, names/IDs/tokens, station permissions, genre, mode flags and sharing URLs. There were no top-level last-played, recent, listening-history or sort fields.
- Repeating the request with `returnAllStations`, `includeStationArtUrl` and `includeStationSeeds` enabled still returned 74 stations. It added `artUrl` and `music` fields, with no station-recency fields.
- No documented recent-play sort parameter or verified chronological ordering was found for this legacy endpoint. An undocumented capability elsewhere in the legacy service cannot be ruled out by these checks.

The [web REST station endpoint](https://6xq.net/pandora-apidoc/rest/stations/) exposes `lastPlayed` timestamps. A follow-up live metadata-only check verified that `X-AuthToken` accepts the existing legacy `auth.userLogin` token: no separate web login or partner GraphQL access is needed. The response returned 73 stations and 72 timestamps; all 73 website station IDs matched legacy station tokens. The extra legacy entry appears to be Shuffle. The production implementation also parsed 72 timestamps successfully, without requesting playlists or starting audio.

Recently Played now merges this metadata by station token into the existing list, sorting timestamps descending with missing dates last and names as a deterministic tie-breaker. The same sort preference and existing name/date-added choices are retained. History loads independently after login, station-list refresh, and the first track of a newly selected station. Website errors produce an unavailable status in the Stations footer when that sort is selected; they do not expire the legacy login or raise playback alerts. Existing legacy login, playlist, feedback, audio and queue behavior is retained.

The metadata client obtains an in-memory CSRF cookie with a HEAD request to Pandora, then sends matching cookie/header values and the existing auth token to the fixed HTTPS station endpoint. Pagination, response size, index/progress and station-ID uniqueness are checked. Timestamp parsing supports ISO 8601 with and without fractional seconds and time-zone offsets. Invalid or absent timestamps are ignored. Cancellation/account-generation checks prevent late metadata from crossing sign-out or a replacement request. No local listening-history fallback is used, and no credentials or raw account responses are written by this metadata path.

Offline checks cover authenticated metadata headers, pagination, date parsing, sort order, incomplete/repeated/error responses, playback after website authorization failure, nonblocking login, independent playback, and stale responses across account changes. The metadata is an optional dependency of station sorting, not a replacement playback API.


## Song Info and full catalog text (2026-10-20)

The session-history popover is replaced by a resizable 600 × 520 Song Info companion, with history/current song on the left and album artwork, song metadata, lyrics, and artist biography on the right. It participates in the same three-window docking/drag geometry, Regular glass, Always on Top, stoplight controls and compact sizing; compact Song Info has no ticker or content. Selection browses metadata only. Current songs appear even before the first audio progress event; confirmed history still excludes unplayed queued tracks.

Static inspection used the publicly served Pandora website assets, acquired from the script URLs in the Pandora homepage. REA analyzed the downloaded `web-app.js` inertly; parent evidence `ev_c3958205e462405563c88d6740245fb44ccb1a628e1675b7c9ea9970252ecc0d`, summary `ev_37e3c198f290e28a2e8a70159035609e9d13e9f49be1cd0b55a99c1461a9998a`. Analyzed asset SHA-256: `web-app.js` `88ae9ac3231c69ddcce32b1d04944396884190feb741bb7ba118874399418880`; focused catalog chunk `ae9c4d89e6b6491075e9057090aebb0fcc947f7533980e3cba791e5b20330b77`; common UI chunk `9f289fbe757c65ab189950ca9830ca1337271f88c9beb83a2da98193c353d3b5`. The static graph was partial (semantic node ceiling), and did not establish runtime execution. Focused source inspection of the website's catalog and common UI chunks identified these request/response shapes:

- `v4/catalog/getDetails` with `pandoraId` supplies canonical track/artist annotations and `artistDetails.bio`. The website's expanded artist view uses that same biography; Mercury does not truncate it.
- `v4/catalog/getFullLyricsV2` with `trackPandoraId` and `returnExplicit` supplies `lyricText`, `credits`, and `trackPandoraId`. This is separate from `trackDetails.lyricData.lyricSnippet`; Mercury never presents the preview as full lyrics.
- `v3/sod/search` with `query`, `types`, `start`, `count`, and `annotate` resolves legacy songs lacking a usable catalog ID. Matching checks song and artist, preferring the album, rather than blindly taking the first search result.

Live metadata-only requests using the legacy login token confirmed full lyrics (2,437 characters for the test track) and artist catalog data. An additional public catalog example supplied a 10,065-character biography with markup. Public/anonymous full-lyrics calls returned no usable text for the tested songs, while the authenticated full-lyrics request succeeded. This is evidence for those requests, not a promise of lyrics availability for every song or account. All lyrics/profile verification logs contained field names, lengths and availability only; no credential, token, full lyric or raw account-response files were saved. Separate newly built native probe executables encountered transient transport failures. An additional live check of the production client through an injected HTTPS probe transport succeeded with the existing legacy login: the illustrated Imagine Dragons track returned 1,876 characters of clean full lyrics and 5,268 characters of biography text after markup conversion; the Ólafur Arnalds track resolved by artist/title search returned 4,799 biography characters and no lyrics, with no metadata errors. The probe transport is temporary and is not used in the app.

The new metadata path reuses the current auth token and matching CSRF cookie/header, retains standard TLS validation, bounds response size, checks cancellation/account epoch, and clears its in-memory cache on logout. It respects the login response's explicit-content-filter flag, defaulting to clean lyrics when unknown. It requests no audio, does not change the legacy playlist/feedback request bodies, and does not expire playback on website errors. Partial lyrics/profile failures preserve available metadata and offer retry. Missing full lyrics are shown as unavailable. Catalog image paths are resolved against the website-configured `https://content-images.p-cdn.com/` base, while absolute image URLs retain HTTPS validation. Biography markup is converted to inert, selectable plain text with paragraph breaks and entity decoding; no web content is executed. Lyric credits and the website's LyricFind attribution are retained.

Offline verification covers full-text/stanza preservation, biography length and Unicode/markup handling, canonical IDs and search matches, session cache, missing lyrics, independent failures, current/history deduplication, and metadata inspection without audio or playlist changes. Hidden window checks exercise all three windows' resize/compact/docking/detach lifecycle.

Presentation update: Lyrics and the thumbnail/About Artist heading now use native disclosure groups, collapsed by default for each selected song. Expanding retains the full supplied text, scrolling and credits; switching songs resets both groups to collapsed.

Compact header update: Song Info now shows a 22-point current album cover and the current-song ticker; the expanded header has no visible title. Ticker/cover hit testing passes through to the native drag/double-click header. Compact Stations now uses a text-only station picker in the saved sort order, unaffected by the expanded search filter; selecting a station starts playback. A small adjacent header area retains drag/double-click expansion, in addition to the existing stoplight controls.

Screen-edge and compact-player update: resizing a compact connected group now preserves a snapped bottom edge (growing upward), fits expansion vertically to the selected visible display, and leaves detached components unchanged. Top-anchored expansion still preserves the top edge. Compact player groups have additional separation and show elapsed/total time. Compacting Song Info resets its selection to the current playback occurrence and follows subsequent songs until expanded again.

## Station management

Source inspection of HermesApp/Hermes commit `78f8bf498e09411299b31a994f3c9fbb3bb4d3b4` covered `Sources/Controllers/{StationsController,StationController}.m` and `Sources/Pandora/Pandora.m`. Hermes creates stations using `music.search` artist/song results and `station.createStation` with `musicToken`, deletes with `station.deleteStation` and `stationToken`, and renames with `station.renameStation`, `stationToken`, and `stationName`. The full Mercury editor also loads `station.getStation` with extended attributes, adds seeds through `station.addMusic`, removes them through `station.deleteMusic` with `seedId`, and removes ratings through `station.deleteFeedback` with `feedbackId`. Artist/song seeds and both feedback lists are shown in full scrollable lists. The name and variety permission flags are respected, and removing the final seed is disabled in the editor. Source was sufficient for these protocol fields; no additional binary analysis was needed.

Mercury uses the existing encrypted HTTPS login for station-management methods, without automatic retries of writes. Station actions guard account lifetime independently of track changes. Successful mutations update the station list immediately; an older in-flight refresh cannot overwrite them. Deleting the current station stops playback only after success and resets the player artwork; unrelated station actions preserve audio. QuickMix cannot be removed or edited, and rename permissions are respected. No live account changes were made for validation: mocked transport, service, player, and hidden native-window checks cover the implementation.

## Saved song history and historical feedback

Hermes `Sources/Controllers/HistoryController.m` uses a 20-song local archive, restores it between launches, and routes feedback for a selected historical Song through `PlaybackController`. `Sources/Pandora/Song.m` preserves song/station identity, date, and rating; `Pandora.m` uses the song's original station for feedback. Ordinary source inspection was sufficient.

Mercury retains the newest 500 confirmed playback occurrences per authenticated Pandora user ID. The core accepts a `PlaybackHistoryStoring` dependency; the Apple filesystem adapter saves a versioned JSON archive atomically in its Application Support `MercuryRadio/PlaybackHistory` directory. SHA-256-derived account filenames, 0700 directories, and 0600 files keep account histories separate and private. The archive contains song metadata, track feedback token, original station token/name, date, UUID, and rating. It excludes signed audio URLs, passwords, login tokens, cookies, lyrics, and biographies. Sign-out clears visible state while retaining the archive for the next login to that same account. Core-only tests and the standalone CLI do not enable storage implicitly.

Song Info shows selected-song feedback buttons and history-row context actions. Historical feedback uses the saved track token and source station (including each Shuffle song's original station). Writes guard account lifetime independently of playback generations. A past occurrence never skips unrelated playback or changes the current occurrence's like state; a dislike on the current occurrence retains skip behavior. Ratings change locally only after Pandora confirms success, and are saved immediately. Removed stations disable feedback; old track-token rejection shows an error without changing the old rating. Corrupt/oversized archives and write failures produce a nonfatal history status, preserving login and music. Tests cover restart/file round trips, account isolation, source-station feedback, rating/account/track races, 500-entry bounds, private modes, excluded audio/auth fields, and nonfatal storage failures.


## Last-station autoplay and interrupted-song restoration (2026-10-21)

Hermes source corroboration: `Controllers/StationsController.m` restores `station.savestate` once on startup and matches it to the last station ID. `Controllers/PlaybackController.m` archives its playing Station. `Pandora/Station.m` archives the playing song/URL, pending songs/URLs, and `lastKnownSeekTime`; `AudioStreamer/ASPlaylist.m` applies that seek when the stream bitrate is ready. This is ordinary source analysis, not a new REA/runtime observation.

Mercury now injects optional `PlaybackStateStoring` into the service. The Mac's `FilePlaybackStateStore` saves a versioned account-hashed, private-mode checkpoint separately from metadata-only history. It carries the selected station, current song and playback occurrence UUID, bounded remaining queue, original playlist fetch time, and latest audio position/duration. Restoring the same occurrence avoids adding another saved-history row. The original 900-second playlist expiry applies across processes using a wall-clock timestamp; expired, completed, invalid or unavailable checkpoints fetch a fresh playlist. A cached stream that fails before advancing gets one fresh-station retry. Skip invalidates the old resumable track even if the next playlist request fails. Checkpoints are throttled to five-second intervals during playback, saved on pause, and captured from the native clock at normal app termination. Explicit sign-out clears the resume file; session expiry retains it for reauthentication.

Settings defaults `autoplayLastStation` to true. PlayerModel restores after authentication on the next main-actor turn, guarded against a disconnect, preference change, or manual station selection. AuthenticationView attempts a remembered Keychain login only on its first appearance in an app session when autoplay is enabled. Sign-out/expiry return to manual sign-in without a retry loop. With autoplay off, selecting the saved station manually still consumes a recent checkpoint. Native AVPlayer prepares and seeks before playing; a Pause while preparing is respected, and old-item callbacks cannot start a replaced item. Storage errors do not stop login or audio.

Validation: 103 offline Pandora protocol checks, 82 service checks, 54 player/storage checks, and 100 hidden Mac window/startup checks passed. A muted 30-second local audio fixture verified native AVPlayer saved-position seeking, pause during preparation, pause/resume, and clear. Mac, generic iOS/iPadOS simulator, and generic tvOS simulator builds passed, as did the macOS CLI build and isolated alias/flag checks. These fixtures do not establish live Pandora URL acceptance after an actual app restart; that remains a user account test.


## Station menu readability and stoplight comparison (2026-10-21)

Song Info's context menu contains two plain text actions, “Thumbs Up” and “Thumbs Down,” with no heading or visible station-name repetition. Image-only SwiftUI menu labels produced blank menu rows during live visual testing, so the text labels are retained for reliability. After rebuilding, opening the actual context menu through native computer use confirmed both text actions are visible; the menu was dismissed without submitting feedback. Station-specific help and accessibility labels remain, and both actions retain their original station routing and availability checks. The station name remains visible in the history row and detail pane.

Pixel analysis of the user-supplied inactive/focused screenshots aligned their rounded window corners with an offset of (+2, -1) pixels from the inactive crop to the focused crop. Estimating the local background and including the antialiased edges gave all three circles a 14 × 14 pixel footprint in both screenshots. Inactive bounds were (9,15)–(22,28), (29,15)–(42,28), and (49,15)–(62,28); focused bounds were (11,14)–(24,27), (31,14)–(44,27), and (51,14)–(64,27), inclusive. Their centers coincide after alignment: this pair shows no button movement or growth. Source inspection also finds no focus-dependent frame updates in PanelTrafficLightsView. Native color/edge rendering and different screenshot crops explain the appearance. No stoplight code was changed. This is screenshot/static-layout evidence, not a separate live focus-transition test.


## Polished mercury playback button prototype (2026-10-21)

The expanded Mac player's play/pause control uses MercuryPlaybackButtonStyle at the existing 48-point circular size. A slightly asymmetric Bézier droplet contour, a softly shaded silver dome, and a curved reflected strip along the dark underside model the user's liquid-mercury references. The surface uses smooth shading rather than diagonal bands or concentric machined rings. A small pointer-relative radial highlight provides interactive sheen, and press shading changes without moving or scaling the control. There is no idle animation or continuously running shader. The original Button action, disabled state, accessibility label, and help remain. Disabled opacity, dark/light presentation, stronger borders with Increase Contrast, and stationary highlights with Reduce Motion are supported. Native window glass, compact playback controls, and the system accent color are unchanged. This is a simulated polished finish, not a new system Liquid Glass material or live environment reflection.

Validation: light, dark, and disabled states were rendered offline; the Mac Debug build and all 100 hidden window/startup checks passed. Native computer use confirmed the silver control in the actual main player, paused it (play symbol), then resumed it (pause symbol) while retaining the song and position. The app was left playing with the updated main player visible.

The droplet revision was checked in the actual player against the supplied reference direction: the soft upper face and dark, curved underside replace the earlier striped-disc appearance. Play and pause were both exercised through native computer use, then playback was resumed. The Mac build and all 100 hidden startup/window checks passed for this revision.

## Mercury control surfaces and winged-note logo (2026-10-21)

The approved droplet finish now backs the expanded player's thumbs, history and skip controls at 32 points, while play/pause remains 48 points. Compact playback buttons use 18-point droplets. Normal and pressed states retain their frames, existing actions, help and accessibility labels; filled thumbs-up still indicates a liked track. The shared style scales its material from the original 48-point drawing so its reflections remain consistent at smaller sizes.

MercuryVolumeSlider wraps native NSSlider and replaces only NSSliderCell.drawKnob artwork with a cached droplet image. The native track, continuous tracking, range, target/action, keyboard and accessibility behavior remain. The knob is drawn square within the existing control area rather than stretching to the native oval knob rectangle.

MercuryMark and Icon Composer's foreground share the union of the original note/wing paths. A shared curved silver reflection spans the silhouette, preserving the blue background; the in-app mark simplifies to light silver shading below 32 points. The icon generator exports the combined silhouette and reflection, along with all ten fallback PNG sizes. Icon Composer's standard, dark, clear and tinted appearances are rendered in docs/design/mercury-icon-review.png. These are simulated vector reflections, not live environmental reflections or a Metal shader. Native window glass and ordinary menu/list treatments remain unchanged.

Validation: the Mac Debug build and 103 hidden startup/window checks passed, including native slider range, connected action and playback-binding regression checks. Live native review confirmed readable controls in the expanded player and a fitting compact row. Changing volume through the native slider accessibility value reached playback and survived progress updates; the original listening volume was restored. The updated app was left playing with its expanded player visible.

## Mercury playback rails with native glass volume knob (2026-10-21)

Playback progress now uses MercuryProgressStyle: a neutral unfilled capsule and a silver filled rail with a bright domed face, dark underside and curved reflection. Volume uses the same rail material in NSSliderCell.drawBar, cached by track size and clipped to the current fraction. The previous custom drawKnob override is removed, restoring macOS's native translucent knob and its interaction/focus states. Neither filled track uses the gold system accent. Volume retains its range, continuous tracking, target/action and accessibility; the compact player shares the updated native slider. Progress remains a read-only ProgressView with its value exposed to accessibility.

Validation: Mac Debug build and all 103 hidden startup/window checks passed. Live native review confirmed silver rails in the active expanded player, the compact volume rail and native knob. Updating volume through accessibility reached the player, and the original listening volume was restored. The app was left running with the expanded player visible.

## Joined circular transport lobes (2026-10-21)

The expanded history, play/pause and skip controls now share a 128-by-48-point mercury surface. Its custom Bézier outline preserves three circular lobes, with a larger center and concave connections to the smaller side lobes. One silver upper face and curved underside reflection span the outline without internal circular borders. Separate 40/48/40-point native Button labels keep independent actions, disabled states, help and accessibility; pressing dims the affected symbol without moving the group. Reduced Motion keeps the highlight stationary and Increase Contrast strengthens the outline. Thumbs and compact controls remain individual droplets.

Validation: Mac Debug build and all 103 startup/window checks passed. Native visual inspection confirmed the distinct lobes and pinched connections in the running player. Center-button pause/resume and the history button's Song Info action were exercised; playback was resumed and the expanded player left visible. Skip retained its original action and availability conditions without deliberately advancing the user's song during this visual check.

## Softer transport connections (2026-10-21)

The joined transport group is now 112 points wide, with separate 32/48/32-point button targets. Each side icon is four points closer to play/pause. Shallower top and bottom connecting curves preserve three circular lobes while reducing the pinched appearance; the shared upper face and lower reflection follow the updated contour. The center button stays 48 points high and wide. Native visual review confirmed the new outline in the expanded player. The Mac Debug build and all 103 hidden startup/window checks passed.

## App icon reflections and menu-bar presentation (2026-10-21)

The winged note's mercury finish now uses curved dark reflections, bright reflected rims, a domed note head and rolled edges. These details also render at title-bar sizes; the prior small-size flat silver fallback is removed. The blue background stays. The shared vector paths regenerate Icon Composer's foreground and all ten fallback app-icon PNGs; standard, dark, clear, tinted and small-size exports are reviewed in docs/design/mercury-icon-review.png.

AppPresence stores Dock, Menu Bar or Both in mercuryAppPresence, defaults to Dock and applies regular/accessory activation policy at launch and when changed. MercuryApp owns a native SwiftUI MenuBarExtra whose insertion follows that preference. Its monochrome template winged note follows macOS menu-bar appearance. The menu shares PlayerModel and PandoraPanels: current song/artist/station, play/pause, skip, station-scoped thumbs, Show Player/Stations/Song Info, sign-in when needed, Settings and Quit. Existing action availability guards remain. Opening a window activates the app; hiding its Dock entry does not close windows or stop playback. If the menu extra is removed, its binding restores Dock mode to avoid losing both access points. The offline UI preview injects a separate non-activating presentation model.

Validation: Mac Debug build and 109 hidden startup/window checks passed, including saved modes, default/fallback behavior, live policy callback switching and recovery after menu-extra removal. Native review verified the Settings picker, transition to Both and Menu Bar, and continued access to the Settings window in accessory mode. The desktop tool could not inspect the system status-menu surface or Dock reliably, so direct status-menu clicks and Dock icon removal were not visually verified through it. The original Dock-only preference was restored through the live Settings picker after testing. The offline UI preview build also passed.

## Separate shallow mercury puddles (2026-10-21)

History, play/pause and skip are separate buttons again at the prior 32/48/32-point sizes and 10-point spacing; unused joined-surface shapes/styles are removed. The shared mercury button material now has a broader, gentler silver face, thinner dark underside and reflected strip, finer normal border and a softer contact shadow with less vertical offset. The footprint and hit targets remain unchanged. Compact and thumbs controls inherit the same lower-profile finish. Mercury rails, the native glass volume knob, app icon and menu-bar settings remain.

Validation: Mac Debug build and all 109 hidden startup/window checks passed. Native visual review confirmed the separate controls and shallower finish in the running expanded player.

## Intermediate mercury depth (2026-10-21)

The separate control material now interpolates the shallow puddle and original raised droplet: a 35-point radial falloff, intermediate face/underside contours and contact shadow, plus subtle blur at reflection transitions. This restores moderate volume while softening the hard boundaries that made the shallow version look cel-shaded. Control footprints, actions, rails and icon are unchanged. Mac Debug build and all 109 startup/window checks passed; the updated finish was reviewed in the native player and left running.

## Shared approved mercury material and silver-gray accent (2026-10-21)

MercuryMetalSurface now owns the approved intermediate-depth face gradients, reflected underside, edge softness and border. Playback buttons retain their existing silhouettes and settings through MercuryDropletMaterial; MercuryIconForeground uses the same material with the original winged-note silhouette, a softly inset upper face and narrow curved lower reflection. MercuryMark uses that foreground over its blue tile. The icon generator renders the same source at 1024 points to a transparent foreground PNG for Icon Composer and regenerates the ten fallback icon sizes. The previous custom SVG reflection bands are removed; source artwork remains vector paths in MercuryTheme.swift. Native standard, dark, clear, tinted and small icon appearances were rendered and reviewed.

AccentColor's former gold values are replaced by adaptive silver-gray: light RGB (0.38, 0.41, 0.45), dark (0.70, 0.73, 0.77). System accent overrides continue to work. Selected station/history row markers use their primary foreground for contrast, while unselected status markers use the app accent. The main liked thumb retains dark glyph contrast on its silver surface and communicates rating through its filled symbol. The unused mint constant is removed. Liquid Glass windows, metal progress/volume rails, and the native glass volume knob remain.

Validation: Mac Debug build and all 109 hidden startup/window checks passed. Native review verified silver-gray Settings toggles, readable gray station selection and current-station icon, and the preserved approved player finish. The updated expanded player was left running. Icon Composer exports verify the actual icon foreground; the desktop tool was not used to force a Dock icon-cache refresh.

## Remember explicit play/pause state across quit (2026-10-21)

PlaybackResumeState now stores optional shouldAutoplay alongside its song, queue and clock; missing values from old version-1 archives preserve the earlier autoplay behavior. RadioSession tracks explicit playback intent independently from observed playing/buffering clock callbacks. PlayerModel.pause records stopped intent immediately, including before audio preparation can report progress. Play, station selection and skip restore playing intent. The native pause used by prepareForTermination captures the final clock without changing the user's intent.

With startup restoration enabled, a valid paused checkpoint restores station/song metadata, elapsed time and duration without creating an audio item or emitting a play event. Explicit Play starts the held song at its saved position. An expired paused checkpoint retains its station without requesting a playlist until Play. Quitting while playing still resumes playback on the next launch; the setting remains the overall opt-out for startup restoration. Existing manual station selection, stream-expiry fallback and checkpoint limits remain. Settings help explains the new pause behavior.

Validation: Mac Debug build, 87 Foundation-only service checks, 62 fake-audio/file-store player checks and 109 hidden startup/window checks passed (258 total). Regression coverage includes paused and expired-paused restoration, legacy archive decoding, explicit resume, pause during preparation, stopped intent surviving a fresh file-store instance, buffering callbacks and the shutdown pause preserving playing intent. Native live testing paused Evenstar at 0:19, quit, then relaunched to the same song and 0:19 with the Play symbol and no automatic audio. Explicit Play resumed that song and advanced its clock; the player was left paused afterward.

## Player companion-window toggles (2026-10-21)

The expanded player's history button now calls PandoraPanels.toggleVisibility(.songInfo), matching the existing options-menu toggle. A 24-point mercury list button at the left end of the volume row toggles Stations independently. The volume row retains its existing 16-point layout height so artwork and transport positions remain stable; the button surface/hit area extends within the surrounding spacing. Show/Hide help and accessibility labels plus Open/Closed accessibility values follow each window's actual visibility, including close and minimize changes. Existing visibility/layout persistence and companion attachment logic are reused. Compact mode retains its existing options-menu window toggles.

Validation: Mac Debug build and 109 hidden startup/window checks passed. Native checks clicked Song Info closed/open and Stations open/closed through the new player buttons, confirming the changing labels. The original companion-window visibility and paused playback at 2:21 were preserved after testing.

## Native mercury vertical scrollbar thumbs (2026-10-21)

MercuryVerticalScroller overrides only NSScroller.drawKnob with a cached, vertically oriented version of the reflective rail material. AppKit retains knob geometry, hit testing, target/action, track clicks, overlay animation, keyboard/accessibility and automatic visibility. The subclass explicitly declares overlay compatibility per NSScroller's public SDK contract. Images regenerate when thumb dimensions, backing scale or Increase Contrast change; disabled alpha is supported. Native track and horizontal scrollbar drawing are unchanged.

An app-owned MercuryScrollbarStyling observer handles NSWindow.didUpdateNotification and installs the subclass only on enabled vertical scrollers inside this process's window content trees. This covers dynamically created SwiftUI lists, nested scroll views, Settings and sheets without swizzling or changing macOS preferences. Existing native target/action, value, thumb proportion and control size survive replacement. Repeated updates reuse installed scrollers. Views that explicitly disable vertical indicators remain untouched. The offline UI preview starts the same styling service.

Validation: Mac Debug build and 115 hidden startup/window checks passed, including six scrollbar checks for vertical-only installation, native actions, scroll position/proportion preservation, idempotent installation, legacy/overlay policy and explicitly hidden indicators. Native review confirmed mercury thumbs in Stations, both Song Info panes and Settings. Wheel scrolling, dragging the history thumb and accessibility value adjustment all moved the list correctly; its initial scroll position was restored. Playback was not changed by these interactions. Song Info was left open for visual review.

## Group expanded player controls (2026-10-21)

The expanded transport row now has three groups: Stations and Song Info toggles on the left, play/pause and skip centered together, and thumbs down/up on the right. Equal-width side groups and equal flexible spacing keep the playback pair centered. All controls retain separate mercury surfaces and existing actions, visibility labels and accessibility behavior. The volume row contains only its speaker icons and native slider; its reserved height and the artwork layout remain unchanged.

Validation: Mac Debug build and 115 hidden startup/window checks passed. Native visual review confirmed all six buttons fit the fixed-width player, with the playback pair centered and the volume slider unobstructed. The updated app was left running.

## Stabilize menu-bar station submenu (2026-10-22)

MercuryMenuBarView no longer observes PlayerModel or PandoraPanels directly. An equatable presentation snapshot contains only the song labels, playback control state, station selection and station list used by the menu. Player notifications are read after assignment on the main run loop; equal snapshots do not invalidate the native menu. This prevents elapsed-time and duration updates from rebuilding the Change Station submenu while it is tracking the pointer. Existing playback and station actions continue to call the live player.

Validation: Mac Debug build and 117 hidden startup/window checks passed. New regression checks verify 100 elapsed/duration updates leave the menu snapshot unchanged while a play-state change updates it. Native hover behavior remains to be checked in the updated running app; current playback was left uninterrupted.

## Direct station submenu entries (2026-10-22)

The Change Station submenu now contains a ForEach of native menu toggles directly, replacing the nested inline Picker whose submenu failed to appear in user testing. Each station carries its own check state and playback action; clicking the current station resumes it rather than deselecting it. Saved sort order and the clock-independent menu snapshot remain.

Validation: Mac Debug build and all 117 hidden startup/window checks passed. Restarted the actual app with the updated build. The desktop tool exposes the app windows but not its menu-bar extra, so submenu hover and selection still require a user check; automated checks do not establish that interaction.

## AppKit status menu replaces SwiftUI MenuBarExtra (2026-10-22)

The SwiftUI submenu variants continued to fail in live user testing. MercuryMenuBarController now owns an NSStatusItem and real NSMenu/NSMenuItem hierarchy. AppPresence still controls Dock/Menu Bar/Both; the app delegate retains the controller and starts its mode subscription. The root menu is rebuilt only through its own menuNeedsUpdate callback, never from playback notifications or submenu callbacks. Change Station owns a populated native submenu with per-station target/action, enabled state and native checkmark. All existing transport, rating, window, sign-in and Quit commands are preserved. Settings dispatches the existing SwiftUI Settings scene command through the main menu, without private selectors. SwiftUI MenuBarExtra and its presentation snapshot are removed.

Validation: Mac Debug build and 122 hidden startup/window checks passed. Native NSMenu tests verify submenu ownership, station count, enabled targets/actions, current-station checkmark, stable menu/item identities across 100 clock updates, submenu callbacks leaving the root intact, dispatch through performActionForItem switching stations, and refreshed checkmarks on the next opening. Restarted Mercury with this build. The desktop interface does not expose status-item hover, so that visual interaction remains unverified; these tests exercise actual AppKit menu objects and dispatch rather than SwiftUI snapshot equality.

## Green compact button without system window-management popup (2026-10-22)

PanelTrafficLightsView now uses PanelCompactButton for green. This is a regular NSButton with a copied native zoom-button drawing cell and native dimensions, rather than the system zoom widget itself. It retains native focus/press rendering, accessibility, tooltips and Mercury’s existing toggleCompact target/action, without the system widget that installs tiling/Sidecar hover behavior. Red/yellow controls and panel resizing/docking behavior are unchanged. No private selectors or system preferences are used.

Validation: Mac Debug build and 126 hidden startup/window checks passed. New checks verify the regular green control retains a drawing cell and the native button dimensions; existing checks exercise compact/expand and stable traffic-light positioning. Restarted the app and clicked the player green button to compact and expand it, preserving native appearance. A sustained hover in compact mode showed no system popup. The player was restored expanded.

## Stable and consistent Stations menus (2026-10-22)

Expanded Stations previously omitted Sort/Refresh from its three-dot menu because those controls also lived in the bottom toolbar; compact mode added them when the toolbar was hidden. Both modes now expose the same Always on Top, Sort stations submenu and Refresh Stations actions. StationPanelMenuButton bridges a borderless native NSButton whose NSMenu snapshot is created on click and left intact during AppKit menu tracking. Sort choices carry native checkmarks and actions that save the shared stationOrder preference. The bottom sort button uses the same implementation with choices directly in its root menu. SwiftUI playback updates do not mutate active menus. The controller reference is weak to avoid retaining the panel owner through its window content.

Validation: Mac Debug build and 131 hidden startup/window checks passed. Regression checks cover expanded/compact option parity, every native sort choice, direct bottom-menu choices, sort action dispatch and refreshed saved checkmarks. Native interaction opened the compact options menu and sort submenu, confirmed the same accessibility tree remained during playback, and selected Recently Played. Expanded options matched, and the bottom menu listed all five choices directly. The original compact station presentation and Recently Played order were restored.
