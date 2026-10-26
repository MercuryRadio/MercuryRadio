# Hermes parity implementation

Work branch: `codex/hermes-feature-parity`, based on `242d68d` on `main`.
The original [source and artifact audit](hermes-feature-parity.md) defines the scope.
Mercury's Swift service, three-window layout, persistent 500-song history, and
Apple-only targets are retained. Shared-service metadata advances to 0.2.0; the
macOS release candidate remains 1.0.0 without creating a release tag. No CLI, Windows/Linux sources, or automatic
GitHub Actions triggers have been restored.

## Feature coverage

| Audited gap | Implementation |
|---|---|
| Media keys / Now Playing | `MPRemoteCommandCenter` play, pause, toggle, next, like/dislike; `MPNowPlayingInfoCenter` metadata, duration, elapsed time, playback state, and artwork. Previous and seek commands remain disabled because Pandora radio does not provide those actions. |
| Song notifications | Opt-in UserNotifications banners, artwork, Skip/Thumbs actions, and optional resumed-playback notifications. Old notifications cannot affect a different current song. Permission is requested only from Settings when enabled. |
| Tired of Song | `user.sleepSong`, main options/Playback/status/Dock actions and shortcut. Successful snooze clears the batch and fetches fresh recommendations without negative feedback. Failures preserve playback. No fixed snooze duration is promised. |
| Audio quality | High/Medium/Low in Settings → Playback; chooses requested extra audio formats with map fallbacks. Applies to newly fetched playlists. |
| Subscriber profile | Decodes subscriber status, attempts Hermes's desktop profile with its own endpoint/cipher, and falls back to the working standard login if rejected. No bitrate guarantee without validating an entitled account. |
| Genres | Add Station → Genres, filter names/categories, create from returned genre tokens. Seed editing retains artist/song search. |
| Last.fm | Desktop token authentication, Keychain session, signed HTTPS requests, Now Playing, actual-listening-time scrobbling, private persistent retry queue, opt-in love/unlove sync after successful Pandora feedback. **API placeholders disable the feature in this build.** |
| AppleScript / song events | Packaged scripting dictionary, playback/feedback/snooze/volume commands, station queries/selection, current-song metadata and URLs. Optional public-metadata-only distributed song-change notification. |
| Lock/screensaver/sleep | Sleep pauses; lock/screensaver pause preferences; optional resume only after all active interruptions end and no manual playback action intervenes. |
| Pandora pages | Available song/artist/album URLs are retained in track/history metadata; flat menu links avoid nested SwiftUI tracking issues. Station list has an Open Station on Pandora context action. Old history without URLs remains usable. |
| Menu bar / Dock | Optional truncated title; logo, artwork, playback-status or title-only icon modes; metadata tooltip; optional Dock art/status badge and native playback menu. Open status menus keep an immutable snapshot. |
| Keyboard | Like/dislike, snooze, volume steps, mute/unmute added to existing app shortcuts. |
| Proxies | System defaults or HTTP(S)/SOCKS overrides; optional audio proxy through public AVAssetResourceLoader byte-range requests. Restart after editing settings. No proxy credential UI. |
| Updater | Official Sparkle 2.10.0, pinned SPM dependency, sandbox installer entitlement, Check for Updates, check/download preferences. **Inactive until a real HTTPS appcast and Ed25519 public key are supplied.** No unsigned replacement or custom installer. |
| Dislike queue | Successful current-song dislike, including from history, discards pending batch before requesting fresh recommendations. Historical feedback on a different song does not interrupt playback. |

## Defaults and account effects

Notifications, lock/screensaver policies, automatic resume, Last.fm, distributed
broadcasts, proxy override, Dock art/status, and menu-bar title customization are
opt-in. Existing launch/autoplay, window layout, appearance, login, and history
preferences remain in place. System sleep now explicitly pauses playback.

No test uses saved Pandora credentials or submits real feedback, station changes,
Last.fm plays, notifications, or updates. Live ratings/snoozes and station creation
are exercised only when a user invokes those features.

## Last.fm release configuration

`MercuryRadio/Resources/LastFM.plist` contains deliberately invalid placeholders.
After API registration, configure the API key and shared secret for release builds.
Release builds must use Mercury Radio’s registered Last.fm identity. No Last.fm password is collected.

Debug builds can load an optional local override from
`Application Support/MercuryRadio/LastFM-Testing.plist` inside the app’s sandbox
container. It contains `APIKey` and `SharedSecret` strings and is read only when
the bundled release configuration is unconfigured. Keep it local with mode 0600;
it is not a bundle resource or repository file. A notice identifies the local
testing configuration. Release builds never read this override. Restart the app
after replacing it, or configure `Resources/LastFM.plist` with Mercury’s own
credentials for release. Keychain sessions are scoped by API key so changing the
application identity requires a fresh authorization.

The desktop authentication flow requests a token, opens Last.fm's authorization
page, and exchanges the approved token when **Finish Connecting** is clicked.
It does not run a callback web server. API-registration homepage/callback
requirements are separate from this desktop flow.

Once configured, enable scrobbling and connect in Settings → Integrations. Session
keys live in `app.mercuryradio.MercuryRadio.LastFM` in Keychain. The retry queue
contains song metadata and a session-key digest, not the key itself, in
Application Support/MercuryRadio/LastFMQueue.json (0600). Entries are scoped to
that Last.fm session and capped at 500. Paused time and restored positions are
excluded from listening duration. Songs must exceed 30 seconds and reach half
their duration or four minutes of listening. Errors do not stop Pandora playback.

Loved-track sync is global to Last.fm, while Pandora feedback remains per station.
It is off by default. A Pandora thumbs down maps to Last.fm unlove, not a ban.

References: [desktop authentication](https://www.last.fm/api/authspec),
[scrobbling rules](https://www.last.fm/api/scrobbling).

## Signed-update release configuration

Sparkle is linked and embedded only in the Mac target. The direct `swiftc` offline
harnesses compile the updater's inactive fallback without fetching a framework.

Before enabling updates:

1. Generate and securely retain the release Ed25519 private key using Sparkle's
   tools. Never commit it or include it in the application.
2. Replace `SUFeedURL` and `SUPublicEDKey` in `MercuryRadio/Info.plist` with the real
   HTTPS appcast and the corresponding 32-byte base64 public key.
3. Increment the release version/build number, then archive, Developer ID sign,
   notarize, and export the Mac application, including
   Sparkle's XPC services. Publish a signed update archive/appcast.
4. Test an actual upgrade from an older installed, signed build before release.

The placeholder `.invalid` feed is explicitly rejected. This development build
neither checks it nor downloads updates. Automatic checks and downloads are off
by default. App Store distribution would require disabling Sparkle in that build.

References: [Sparkle setup](https://sparkle-project.org/documentation/),
[sandbox integration](https://sparkle-project.org/documentation/sandboxing/).

## Automation examples

Open Mercury Radio's dictionary in Script Editor. Examples:

```applescript
tell application "Mercury Radio"
    get title of current song
    get name of every station
    set playback volume to 60
    playpause
    -- set current station to first station whose name is "Piano Radio"
end tell
```

Other commands: `play`, `pause`, `next song`, `thumbs up`, `thumbs down`,
`tired of song`, `increase volume`, `decrease volume`, `maximize volume`,
`mute`, `unmute`. Playback state uses `playing`, `paused`, `stopped` enumerators.
Position and duration are read-only seconds; volume is 0–100.

With broadcast enabled, listen for
`app.mercuryradio.MercuryRadio.songChanged` through DistributedNotificationCenter.
The notification's `object` string is a bounded UTF-8 JSON payload with `title`,
`artist`, `album`, `station`, and `playing`, without Pandora track/auth tokens.
`userInfo` is nil, as [required for sandboxed senders](https://developer.apple.com/documentation/foundation/distributednotificationcenter/post(name:object:userinfo:)). Old Hermes scripts must target Mercury Radio's name
and dictionary; this is not an impersonation of Hermes's bundle identifier.

## Review before calling this release-ready

Offline checks prove routing, decoding, state, timing, and packaging—not complete
live 1:1 parity. Manually verify:

- Mac media keys / Control Center while Mercury is inactive, including another
  media app being present; artwork and paused-state presentation.
- Notification permission, artwork, action buttons, and stale-notification guards.
- Live Pandora snooze, genre creation, subscriber entitlement and each quality.
- Lock/screensaver/sleep nesting; manual pause or station changes prevent a stale
  automatic resume.
- Script Editor command/query round trips in the signed app, station selection,
  and optional distributed events.
- Native menu-bar title/artwork modes, Dock menu/art/status, menu tracking, and
  accessibility/appearance on the user's Mac.
- Actual HTTP CONNECT / SOCKS proxy and byte-range audio playback. Audio proxying
  forwards incoming chunks with byte-range accounting and no whole-song buffer;
  the default direct streaming path is unchanged. Do not claim this is a proxy-authentication client.
- Last.fm after API configuration, and a real signed Sparkle update after release
  infrastructure exists.
- Signed/notarized distribution, and physical iPhone/iPad/Apple TV QA separately.

The initial mobile/TV interfaces have not become Hermes-equivalent desktop UIs.
Their shared service/audio code must continue to compile, while this parity work
primarily targets the macOS client that replaces Hermes.

## Validation completed on this branch

- Mac Debug and Release builds now succeed with Apple Development signing and
  pass strict recursive signature verification. Earlier generic iOS/iPadOS and
  tvOS simulator builds passed with code signing disabled.
- 757 offline assertions pass: 132 protocol, 94 service, 62 player, 53 docking,
  226 panel-window, 132 startup/menu, and 58 additional parity checks.
- Muted production AVPlayer probe using a local silence file passes clock,
  pause/resume, saved-position seeking, pause during preparation, and clear.
  The same AVPlayer checks also pass through loopback-only HTTP and SOCKS5
  proxies using the production resource loader and generated silence.
- `sdef` extracts the packaged application's dictionary; packaged Info.plist
  contains typed scripting/updater keys, and Sparkle's framework and installer
  XPC service are embedded.
- Four native Settings views were rendered offscreen with fixture data to inspect
  form content. This is not a full interactive window/toolbar test.
- Project/plist validation and `git diff --check` pass. The existing local
  CoreSimulator/Xcode version mismatch still prevents actual simulator launches;
  generic simulator builds succeed. No device release readiness is implied.

Repeatable commands are listed in the root README. `scripts/check-media.sh`
accepts a local `file://` audio URL for a muted probe. The dedicated parity suite
uses isolated settings and test services and never starts native notifications,
Last.fm authentication, media-key registration, or a real Pandora session.

## Now Playing artwork crash correction

Crash reports from October 22 identified a Swift MainActor queue assertion in the
artwork callback. MediaPlayer requests artwork on a background queue, while the
original closure inherited MainActor isolation from its construction site.
Artwork handlers now originate in explicitly nonisolated factories and use
private image copies. The lazy Dock artwork handler follows the same rule.
Remote-command callbacks are also nonisolated and dispatch only their player
actions onto MainActor. Background-queue regression checks cover both artwork
paths, snapshot stability, and media-key action dispatch without registering
system controls or using an account.

## Station mutation response corrections

New stations are published immediately, then hydrated from the artwork-enabled
station list. The merge updates only the created station's artwork, preserving
concurrent edits and playback recency. Existing artwork survives a basic creation
response. An artwork fetch failure does not undo or misreport successful creation;
account changes and deleted stations reject stale hydration replies.

Successful mutation acknowledgements accept omitted or null result payloads.
Pandora failure responses remain errors, and data-returning methods still require
a result. Regression fixtures cover deletion acknowledgement variants, immediate
artwork for song/search creation, existing artwork, and unavailable artwork.

## Broader station search

Artist/song station-seed searches request `includeNearMatches: true` on every
`music.search` call. The default request could return a single exact suggestion
for a common first name. Live verification of “michael” now includes Michael
Jackson, Michael Bolton, Michael Bublé, other artists, and song matches. Mercury
retains Pandora's ordering and deduplicates only by music token; there are no
artist-specific query rewrites or exceptions.

## Unique genre search results

Genre stations repeated across Pandora categories are merged by their seed token
before filtering or selection. A single result retains its category memberships,
so category searches continue to work. Distinct tokens with the same display name
remain separate. Live verification of “ambient” shows four distinct stations and
only one Electronic Ambient row; selecting it highlights just that row.

## Signed builds for notification permissions

Run Mac development builds with Xcode code signing enabled. A compile-only build
using `CODE_SIGNING_ALLOWED=NO` left the executable with a linker-generated ad-hoc
identity (`Mercury Radio`) instead of the bundle identity
(`app.mercuryradio.MercuryRadio`). macOS rejected notification authorization
before presenting a permission alert. Apple Development signed Debug and Release
builds pass strict signature verification. The signed Debug build's notification
service identity check succeeds, and live authorization enabled the song
notification preference. No private notification entitlements are required.

During computer-use testing, macOS may silence the system permission alert while
the display is shared or recorded. The user can approve it locally or use the
Notification Settings link. Permission-request errors now show macOS's error
message, and repeat requests are disabled while one is pending.

## Dock playback indicator rendering

Playback status is now composited directly into the Dock image, over either the
bundle icon or the album cover. It does not depend on notification badge
permission. System Settings showed Mercury authorized for desktop alerts only;
the previous `NSDockTile.badgeLabel` path could therefore be suppressed even when
the app preference was enabled. A dark circular play/pause overlay replaces that
path. Disabling the setting removes the overlay, and disabling both Dock image
options restores the bundle icon through AppKit. Rendering checks verify that
plain, playing, and paused images differ and render safely off the main thread.
Use `scripts/check-parity.sh --dock-preview /path/to/AppIcon.icns` to produce
`/tmp/mercury-dock-playing.png` and `/tmp/mercury-dock-paused.png` for visual review.

## Live self-checks — October 22, 2026

The following were exercised against the signed running Mac app, beyond fixtures:

- **AppleScript:** Script Editor queried playback state, integer volume, station
  count, station objects/current station, track title/artist, position and duration.
  A volume write read back correctly and the original reported volume was
  restored. Play/pause commands worked: position stayed at 30.286 seconds while
  paused and advanced to 32.000 seconds after resuming.
- **Paused relaunch:** after quitting at approximately 32.316 seconds, the same
  song returned paused at its saved position. History retained the entry.
- **Distributed song events:** a separate process received a real song-change
  notification. It contained exactly the five expected public metadata fields;
  `userInfo` was nil and there were no track/authentication tokens.
- **Live SOCKS5:** a loopback-only forwarding server saw both Pandora API hosts
  and an audio CDN host. One audio tunnel received 7,315,801 encrypted bytes;
  playback clock advanced in the real app. No TLS interception or certificate
  installation was used. The added shared HTTP relay also returned HTTP 200
  from Pandora. Original network mode and blank host/port settings were restored,
  and the temporary SOCKS server was stopped afterward.
- **Packaging:** Debug and Release signatures pass `codesign --verify --deep
  --strict`. Gatekeeper rejects the current Release app as a public distribution
  artifact: it is an Apple Development build, not a finished Developer ID signed
  and notarized release. No public release readiness is implied.
- **Regression:** 62 player checks and 132 startup checks passed again.

No Pandora feedback, snoozes, or station edits were submitted in this run. Last.fm
scrobbling remained disabled. Physical media-key routing between competing apps,
notification actions, lock/sleep behavior, a real Sparkle upgrade, and device QA
remain separate live checks.

### Follow-up manual verification and Space shortcut

The user confirmed physical media keys, notification actions, sleep/wake and
paused sleep/wake behavior, and Last.fm scrobbles appearing in listening history
without duplicates.

Play/pause now uses unmodified Space in the player, station, and song-info panels
instead of Command-P. Text editors and attached sheets keep their normal keys;
Settings retains native keyboard navigation. Repeated key-down events do not
repeatedly toggle playback. The signed Debug build passed, and live UI checks
verified pause/resume plus inserting a space in the station search field.
The startup regression rerun stopped at the detached-window geometry assertion
("All three windows retain their detached positions, sizes, and compact geometry");
that suite is not recorded as passing for this change.

### Layout regression resolved

The detached-layout failure was a one-point player-width change: on an odd-width
desktop, centering at a half-point origin allowed AppKit to expand the initial
320-point frame to 321 points. Restoration used the intended 320-point width.
Initial placement and Reset Window Layout now round the player origin while
retaining its fixed size. The reset assertion permits half a point of centering
error and also verifies the exact 320×420 size. All 132 startup checks pass again.
