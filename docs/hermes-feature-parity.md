# Hermes → Mercury Radio feature audit

Audit date: 2026-10-22. This is a source/static-artifact comparison, not an authenticated runtime test of Hermes or a certification that either client's legacy endpoints still work.

**Scope update:** The macOS CLI was subsequently removed. References to its presence below describe the audited baseline, not the current product.

Reference source: HermesApp/Hermes commit `78f8bf498e09411299b31a994f3c9fbb3bb4d3b4`, available locally in the ignored `Hermes_Repo/` checkout. Mercury baseline: `f26cf00`. Installed reference: Hermes 1.3.1 (2058), `/Applications/Hermes-Pandora.app/Contents/MacOS/Hermes`, SHA-256 `b1ef8e8b09b82f8fb7ee370b1b147e6c74a532ad4c75991be7026863d7aaf3f8`.

## Implementation follow-up

The `codex/hermes-feature-parity` branch implements the gaps below. This table records
**the original audit baseline**, not the branch's current feature availability.
See [implementation status, release configuration, and review steps](hermes-parity-implementation.md)
for the current state. Last.fm API registration and signed-update distribution remain
external setup requirements; offline checks do not establish live feature parity.

## Originally missing or partial features

| Feature Hermes provided | Mercury status | Hermes source evidence |
|---|---|---|
| Media keys and system Now Playing metadata/remote controls | No explicit integration. Current shortcuts work inside the app; no `MPRemoteCommandCenter` or `MPNowPlayingInfoCenter` integration. | `Sources/Controllers/PlaybackController.m:124` registers remote commands; `Sources/HermesAppDelegate.m:656` publishes metadata. Release/debug and OS conditions affect Hermes's media-key path. |
| New-song/resumed-playback notifications with artwork and playback actions | Missing. Internal NotificationCenter observers are not user notifications. | `Sources/Integration/Growler.m:25` gates notifications by preferences; the macOS branch builds notifications and handles Skip/feedback actions. Some historical presentation uses private APIs; those should not be copied. |
| “Tired of Song” temporary snooze without thumbs-down | Missing. | `Sources/Controllers/PlaybackController.m:530` submits the action and skips; `Sources/Pandora/Pandora.m:706` sends `user.sleepSong` with the track token. Hermes's UI describes a month; present-day server duration/availability was not tested. |
| Selectable High/Medium/Low audio quality | Partial: Mercury chooses the highest available map URL automatically, then falls back to medium/low. No bandwidth preference. | `Sources/Pandora/Station.m:126`, `Sources/Controllers/PreferencesController.h:39`. Mercury: `MercuryRadio/Pandora/PandoraClient.swift:638`. |
| Subscriber-aware client profile and additional stream URLs | Not implemented as Hermes did it. Mercury requests subscriber status but does not decode/use it to switch profiles. This does not establish that current Mercury audio sounds worse. | `Sources/Pandora/Pandora.m:263` switches subscriber login profile; `:453` requests additional formats. Actual bitrates/entitlements need live validation; old comments are not a current service guarantee. |
| Browse genre/category stations when creating a station | Missing; Mercury creates stations from artist/song searches. | `Sources/Controllers/StationsController.m:421`, `:472`, `:509`; `Sources/Pandora/Pandora.m:534` fetches genre stations. |
| Last.fm listening history and optional rating/loved-track synchronization | Missing. | `Sources/Integration/Scrobbler.m:111`, `:124`, `:145`; preferences in `Sources/Controllers/PreferencesController.h`. Old integration's current service compatibility untested. |
| AppleScript control/query interface and distributed song-change events | Missing. The former standalone CLI did not automate the GUI and has since been removed. | `Resources/Hermes.sdef`, `Sources/Integration/AppleScript.m`, `Sources/Controllers/HistoryController.m:67`, `README.md`. |
| Pause on screen lock/screensaver, optional resume on unlock/stop, explicit system-sleep pause | Mercury uses supported system-sleep, optional display-sleep, and optional user-session switching events with guarded resume. Exact lock/screensaver triggers are intentionally omitted because their notifications are undocumented. | `Sources/Controllers/PlaybackController.m:590–630`; `Sources/HermesAppDelegate.m:694`. |
| Open song/artist/album/station on Pandora | Missing as user-facing actions; Mercury instead displays rich metadata inside Song Info. | `Sources/Controllers/HistoryController.m:143–161`, `Sources/Controllers/PlaybackController.m:553–579`, `Sources/Controllers/StationController.m:169`. |
| Menu-bar song title, album-art/status-icon options, rich hover text; Dock album art/play-state overlay and Dock playback menu | Missing customization/actions. Mercury already has Dock/Menu Bar/Both modes and status-menu playback/station controls. | `Sources/HermesAppDelegate.m:64`, `:535`, `:570`, `:579`, `:639`. |
| More keyboard actions, including volume steps and like/dislike | Partial: Mercury has its own fixed app shortcuts, fewer than Hermes. No need to reproduce old key assignments or obsolete drawer/toolbar shortcuts. | `Documentation/KeyboardShortcuts.md`, `Sources/Integration/AppleScript.m:57–99`. |
| Explicit HTTP(S)/SOCKS proxy preferences, optional audio proxying | Missing app override/settings. Standard URLSession/system behavior must not be mistaken for no system proxy support. | `Sources/Controllers/PreferencesController.m:157`, `Sources/URLConnection.m`, `Sources/Controllers/PreferencesController.h:40–46`. |
| In-app update checks and automatic downloads | Missing. Hermes used Sparkle. This is a distribution choice, not a Pandora playback feature. | `Resources/English.lproj/MainMenu.xib:27`, `:981`, update preferences in the same XIB. |
| Dislike discards the already-fetched batch before requesting new recommendations | Behavior differs. Mercury submits dislike and advances through its existing queue unless expired/empty. This does not invalidate Pandora's saved feedback. | `Sources/Controllers/PlaybackController.m:518` explicitly clears the related pending batch. Mercury: `MercuryRadio/Services/RadioSession.swift:379`, `:486`. |

Mercury implementation absence was checked across active `MercuryRadio/`, `AppleApp/` and `AppleCLI/` Swift/plist/scripting files, not inferred from missing UI labels alone. Relevant current sources include `MercuryRadio/MercuryRadioApp.swift`, `MercuryRadio/AppPresence.swift`, `MercuryRadio/AppearanceSettingsView.swift`, `MercuryRadio/Services/RadioSession.swift`, `MercuryRadio/Pandora/PandoraClient.swift`, and the audio adapter.

## Already covered or improved

- Direct login, remembered credentials, streaming, play/pause/skip, volume and per-station thumbs feedback.
- Search/select/play stations, artist/song station creation, delete/rename, seed editing, and feedback management.
- Persistent history and feedback on historical songs, preserving their original station. Mercury keeps 500 entries; Hermes normally trims to 20.
- Last-station restoration, saved song/queue/position and paused intent. Stream expiration still limits resumability.
- Artwork preview, always-on-top behavior, Dock/menu-bar availability and menu playback commands.
- Mercury adds Recently Played sorting, station thumbnails, integrated lyrics/biography, separate snapping/compact companion windows, and saved layouts. A standalone macOS CLI existed at the audited baseline and has since been removed.
- QuickMix/Shuffle returned in the station list is playable. No evidence of a QuickMix-membership editor was found in the audited Hermes source either, so that is not a confirmed parity gap.
- No bookmarks, equalizer, general sleep timer, or custom output-device picker were established in this Hermes audit; do not add them to a Hermes parity backlog on that basis.

## What to do before 1.0

Full parity is not required for a focused 1.0. The highest-value missing native behavior is media-key/Now Playing support. Song notifications and “Tired of Song” are useful additions if they are part of the intended baseline. Verify subscriber audio behavior if premium accounts are in the release scope. The queued-dislike difference merits a deliberate decision and regression test if changed.

Last.fm, scripting, genre browsing, icon customization, proxy overrides and an updater can be explicitly deferred. The updater decision depends on the intended distribution channel. This audit does not assess signing/notarization, packaging or full device QA, and does not label the initial mobile/TV targets release-ready.

## REA corroboration and limits

New static Hopper records are retained in [hermes-feature-audit-rea.json](hermes-feature-audit-rea.json). They corroborate compiled presence and selected implementations; they do not demonstrate successful live service behavior.

- `ev_a41c8093dd2153789539c01275075c38f8dcfdf7b65fa2b6670c4390e6d11283`: named procedures for genre creation, tired-song API/action, media keys, screen lock/screensaver policies, scrobbling and notifications in the installed binary.
- `ev_a2a479a3dc285685bb69e3f4b9f5637da6b9eca95ad696f9b5946d83d12e1091`: `-[Pandora tiredOfSong:]` calls `user.sleepSong` with a track token.
- `ev_920e7df81ca68c87d09930b000c8c42cd77a5434822cef5202aca7bebf95b882`: `-[PlaybackController pauseOnScreenLock:]` reads the preference, pauses and records the lock-induced pause.
- `ev_7c2df6d309881d0c33eb4067c12e61760defdc0a1fa816954f71400368fe8446`: installed media-key handler processes system-defined media-key events. Its recovered switch is not a full proof of all key behavior; source supplies routing details.

Coverage: source menus/XIB preferences, controllers, Pandora methods, integrations, scripting dictionary, keyboard documentation, active Mercury source and selected installed-binary methods. No new Pandora login, Hermes playback, Last.fm authentication or external endpoint probes were performed. Historical endpoints remain unverified. The REA target was closed after inspection. No app behavior/version was changed by this audit.
