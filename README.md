<p align="center">
  <img src="docs/design/mercury-default.png" width="112" alt="Mercury Radio app icon">
</p>

<h1 align="center">Mercury Radio</h1>

<p align="center">
  A native multiplatform Pandora client for Apple devices.<br>
  Liquid Glass windows. Liquid-mercury controls. Your stations, close at hand.
</p>

<p align="center">
  <img src="docs/badges/macos.png" height="42" alt="Requires macOS 26 or later">
  <img src="docs/badges/swift.png" height="42" alt="Built with Swift 6">
  <img src="docs/badges/interface.png" height="42" alt="Native SwiftUI and AppKit interface">
  <img src="docs/badges/vibe-coded.png" height="42" alt="Vibe Coded — developed with AI assistance">
</p>

Mercury Radio is one multiplatform Apple app. On Mac, it brings Pandora to a small, focused desktop player with companion windows for your stations and song information. iPhone, iPad, Apple TV, and Apple Vision Pro use a separate SwiftUI interface within the same app target. It connects directly to Pandora without requiring Hermes to be installed or running.

**Based on Hermes:** Mercury Radio is a modernized fork of the open-source [Hermes Pandora app](https://github.com/HermesApp/Hermes). We adapted Hermes’s
Pandora protocol code to Swift and rebuilt the interface with SwiftUI and AppKit to run on current Apple operating systems. The app targets macOS 26 and later, with initial iOS/iPadOS, tvOS, and visionOS support in the same multiplatform target. The original Hermes authors’ copyright and MIT license notices are preserved in this project.

**Unofficial, independent project:** Mercury Radio is not affiliated with, endorsed by, or sponsored by Pandora. The project is distributed free, with no project advertising, paid tiers, in-app purchases, or project fundraising. Open-source licensing does not grant permission to access Pandora's service or use its content. This project was created for personal use and educational
purposes only. Your use of Pandora through this application remains subject to [Pandora’s Terms of Use](https://www.pandora.com/legal). You are responsible for all activity on your Pandora account and use this application at your own risk. To the fullest extent permitted by applicable law, the project's author and contributors disclaim liability for account activity or any loss, restriction, suspension, or termination resulting from use of this application.

[Features](#features) · [Screenshots](#screenshots) · [Build and run](#build-and-run) · [Keyboard shortcuts](#keyboard-shortcuts) · [Development](#development) · [Changelog](CHANGELOG.md)

## Screenshots

<p align="center">
  <img src="docs/screenshots/player.png" width="320" alt="Mercury Radio player with liquid-mercury playback controls">
  <img src="docs/screenshots/stations.png" width="300" alt="Stations list sorted by Recently Played">
</p>

*Player and Stations: separate windows that snap together and move as a group.*

![Song Info showing saved song history and track details](docs/screenshots/song-info.png)

*The resizable Song Info window keeps listening history, track details, artwork, lyrics, and artist information together.*

<p align="center">
  <img src="docs/screenshots/compact-player.png" width="320" alt="Compact player with playback, feedback, time, and volume controls"><br>
  <img src="docs/screenshots/compact-song-info.png" width="620" alt="Compact Song Info window with the current song ticker">
</p>

*Compact Player and Song Info keep playback controls and the current-song ticker within reach.*

Screenshots show the current native macOS views with fictional sample music data. Appearance follows macOS settings and can vary with the desktop behind the windows.

## Features

The following describes the primary Mac interface. Other platforms currently
provide sign-in, station selection, playback, and rating controls.

iPad has one side panel with **Stations** and **Song History** tabs beside the
main player. Choose **Settings → iPad Layout → Panel position** to place it on
the left or right; the choice is remembered on that device. The sidebar button
shows or hides the panel; use its tabs to switch between stations and history. In narrow iPad windows, the panel opens as a sheet with a Done button.
iPhone retains its separate player and station screens. The iPad player fits the
complete album cover to its available canvas in portrait or landscape, with
letterboxing when needed. Playback controls and song information float above it
using native Liquid Glass. Tap the artwork outside the controls to hide them,
and tap again to bring them back. Album-derived ambient colors gently drift in
the surrounding space; Reduce Motion keeps the background still.

On iPhone and iPad, pull down in **Stations** to reveal search. On iPad,
the search field appears below the Stations/Song History tabs. Search for an
artist or song and tap **+** to add a Pandora station and start playing it. Once
playback starts, the main player opens automatically. Swipe left on a station
and choose **Remove**, or touch and hold for the same action. A centered alert
asks you to confirm. Confirming removal
deletes the station from your Pandora account across devices; removing the
playing station also stops its playback. QuickMix cannot be removed.

### Listen

- Stream Pandora stations directly with native AVPlayer playback.
- Play, pause, skip, adjust volume, and give songs thumbs up or down.
- Click an already selected thumb to remove it. Thumbs down still skips immediately; undo it from Song Info/history without interrupting the next song.
- Use system media controls and Now Playing metadata, including album artwork.
- Snooze a song with **Tired of This Song**, without giving it a thumbs down.
- Choose High, Medium, or Low stream quality; subscriber accounts try the desktop profile with a fallback to the standard login.
- Pause on system sleep, optionally pause when displays sleep or you switch users,
  and optionally resume when those interruptions end. Screen locking or starting
  a screensaver alone does not trigger these options.
- Enable native song notifications with artwork and Skip/Thumbs actions.
- See album artwork, song title, artist, album, and elapsed/total time.
- Click album artwork to open a full-size preview, and open available song, artist, album, and station pages on Pandora.
- Restore the last station on launch, with an optional autoplay setting.
- Resume a still-valid song at its saved position after a short break. A station left paused stays paused when the app reopens.

### Manage your stations

- Browse artwork thumbnails and filter stations by name.
- Sort by **Recently Played**—the default—name, or date added, in either direction.
- Keep the station you just played at the top when sorting by Recently Played.
- Single-click to select; double-click or press Return to start listening.
- Create stations from artist/song searches or browse Pandora’s genre categories.
- Rename stations, add or remove artist/song seeds, and review or remove station feedback in the full station editor.
- Delete stations with confirmation, and refresh changes made on Pandora.
- Play your existing **QuickMix (Shuffle Stations)** mix when it is available in your account.
- Show or hide QuickMix in Mac Settings → General → Stations or iPhone gear menu → Settings → Stations. It is shown by default; hiding it does not delete the mix or stop playback.

### Explore Song Info

- Browse up to **500 recently played songs**, saved locally between sessions.
- See the original station for each song and rate earlier songs on that station.
- View larger album artwork and song, artist, album, and station details.
- Read complete lyrics and artist biographies when Pandora supplies them, with attribution.
- Expand Lyrics and About the Artist when needed; both begin collapsed.
- Browse history without interrupting the music.
- Create and play a new station directly from a song in history.

### Arrange your workspace

- Use three independent windows: **Player**, **Stations**, and **Song Info**.
- Snap windows together, detach them, and move attached windows as a group.
- Hold Option while dragging to move a window independently without snapping.
- Compact or expand any window with its green button or a double-click on its draggable header.
- Use quick station selection in compact Stations and an artwork/song ticker in compact Song Info.
- Keep the app **Always on Top** from the View menu or window options.
- Restore window positions, sizes, compact states, and open/closed status between sessions.
- Reset the layout from Settings to return the player to the center of the screen.

The Player has a fixed expanded size. Stations and Song Info are resizable. Song Info defaults to **620 × 420 points**, matching the combined default Player/Stations widths and their shared height.

### Choose how Mercury appears

- Show Mercury Radio in the **Dock**, **menu bar**, or **both**.
- Control playback and ratings from the menu bar, change stations through a submenu, or open any companion window.
- Enjoy native Regular Liquid Glass windows with reflective liquid-mercury controls, progress rails, volume tracks, and scrollbar thumbs.
- Follow macOS light/dark appearance, system accent overrides, and accessibility preferences.
- Optionally open Song Info automatically when the first station is selected.

### Keep your login and history local

- Optionally remember your Pandora login in **Apple Keychain**. On iPhone and iPad,
  Mercury automatically tries that saved login once per app launch. If sign-in
  fails or you cancel it, you can sign in manually; signing out removes the saved login.
- Store listening history separately for each account.
- Optionally sync the newest 500 history entries between Mac and iPhone with
  iCloud. **Off by default on every device**; enable **Sync song history with
  iCloud** in Mac Settings → General → Song History, or the iPhone player’s
  gear menu → Settings. Both devices need the same iCloud and Pandora accounts.
- Turning sync off keeps local history and leaves previously synced iCloud data
  in place. Playback and local history continue working without iCloud.
- Developer setup and two-device validation: [iCloud history sync](docs/icloud-history.md).
- Keep passwords and login tokens out of preferences and the song-history archive.
- Stop playback and remove the saved app login when signing out.

## Platform status

| Platform | Xcode target / scheme | Status |
|---|---|---|
| macOS 26+ | `MercuryRadio` | Existing native Mac interface and integrations |
| iOS / iPadOS 26+ | `MercuryRadio` | Initial touch interface; needs device testing and polish |
| tvOS 26+ | `MercuryRadio` | Initial focus/remote interface; needs device testing and polish |
| visionOS 26+ | `MercuryRadio` | Native windowed SwiftUI interface; needs device testing and polish |
| watchOS | Planned separate companion target | Controller planned; not implemented in this project yet |

The project follows [Apple’s multiplatform target configuration](https://developer.apple.com/documentation/xcode/configuring-a-multiplatform-app-target).
There is **one app target and one shared scheme**, with platform-specific source,
resource, and build settings. The Mac keeps its AppKit/SwiftUI panel interface,
menu bar, Dock controls, AppleScript, Last.fm integration, and Sparkle updater.
Other destinations use the Apple SwiftUI interface and share the same Pandora
service, player, audio, credential storage, bundle identifier, and app version.
Sparkle and Mac-only resources are included only in Mac builds. Mac Catalyst is
not enabled; macOS uses the existing native Mac implementation.

## Build and run

You need a Mac running **macOS 26 or later**, Xcode with Swift 6 support and the SDKs for the destinations you want to build, and a Pandora account that can access the service in your region.

1. Clone the repository and open `MercuryRadio.xcodeproj`.
2. Select the **MercuryRadio** scheme and **My Mac**.
3. Build and run, then sign in to Pandora.
4. Choose whether to remember the login in Keychain, and double-click a station to play it.

For a local development build, configure your Apple development team in Xcode’s Signing & Capabilities settings, then run:

```sh
git clone https://github.com/MercuryRadio/MercuryRadio.git
cd MercuryRadio

xcodebuild -project MercuryRadio.xcodeproj \
  -scheme MercuryRadio -configuration Debug \
  -destination 'platform=macOS' \
  -derivedDataPath build build

open "build/Build/Products/Debug/Mercury Radio.app"
```

Use code signing for the app you run: macOS needs its signed bundle identity for features such as notification permission requests. `CODE_SIGNING_ALLOWED=NO` can be used for compile-only checks in a separate derived-data directory, but those bundles should not replace the signed app used for testing.

For every platform, select the **MercuryRadio** scheme, then choose the destination:
My Mac, an iPhone/iPad simulator, an Apple TV simulator, or an Apple Vision Pro
simulator. Device builds require an Apple signing configuration. The project was
converted using Xcode 27.1; install the corresponding simulator runtimes to run
those destinations.

For simulator compilation without signing, replace the destination below with
`generic/platform=tvOS Simulator` or `generic/platform=visionOS Simulator` as needed:

```sh
xcodebuild -project MercuryRadio.xcodeproj \
  -scheme MercuryRadio -configuration Debug \
  -destination 'generic/platform=iOS Simulator' \
  -derivedDataPath /tmp/mercury-ios-build CODE_SIGNING_ALLOWED=NO build
```

Simulator compilation does not establish live login, physical-device audio,
background playback, complete platform-specific icons, or distribution readiness.
The non-Mac interfaces remain starting points; the feature list and screenshots
above describe the existing desktop app.

Xcode resolves the official Sparkle package for signed Mac software updates; its framework is linked only on macOS. Release-feed configuration is documented in the [parity implementation notes](docs/hermes-parity-implementation.md).

## CarPlay (iPhone)

Launching Mercury from the car initializes its saved-login flow without opening
the phone app first. Saved credentials require an unlocked iPhone; if needed,
unlock the phone and the pending startup sign-in continues automatically.
Missing or rejected credentials still require signing in on the phone.

The iOS app includes an initial CarPlay audio integration: station browsing and
refresh, Now Playing title/artist/album/artwork, play/pause, skip, and thumbs-up/
down controls. The car and phone use the same player and account session.
Account setup and station management stay on the iPhone. The car display never
asks for a password. Restoring playback after a saved login follows the existing
autoplay-last-station preference.

**Apple approval required:** A dedicated CarPlay app requires Apple's approved
`com.apple.developer.carplay-audio` entitlement and a matching signing profile.
Adding the source code does not grant approval or make the app appear in a car.
See [Apple's CarPlay program](https://developer.apple.com/carplay/) and
[request access](https://developer.apple.com/contact/carplay/).

The entitlement is **off by default** so normal iOS builds continue to sign
without requesting an unapproved capability. After Apple approves this app ID,
set the target's user-defined build setting `MERCURY_IOS_ENTITLEMENTS` to
`AppleApp/CarPlay.entitlements` for the approved iOS configuration and use a
matching provisioning profile. Mac, tvOS, and visionOS builds do not request
this entitlement. No account changes, entitlement request, or profile creation
are performed by the project scripts.

See [CarPlay implementation and testing](docs/carplay.md) for verification and
remaining device requirements. CarPlay simulator/vehicle behavior is not yet
validated; this is an initial implementation, not a released CarPlay app.

## Manual proxy testing

For a temporary local proxy that forwards real Pandora HTTPS traffic, run:

```sh
python3 scripts/dev-http-proxy.py --port 8899
```

In Mercury’s Advanced settings, choose HTTP / HTTPS Proxy, set Host to
`127.0.0.1` and Port to `8899`, enable **Also proxy audio streams** to include
music, then restart Mercury. Refresh stations or search for an artist to exercise
API requests, and start another station to exercise fresh audio connections.
The Terminal logs CONNECT destinations and transferred byte counts, without
recording URLs, headers, credentials, or decrypted traffic.

To test SOCKS5 too, run `python3 scripts/dev-http-proxy.py --port 8899 --socks-port 8898`
and select SOCKS Proxy with port `8898` in Mercury. Stop any existing proxy on
port 8899 before starting that command.

The proxy uses only Python’s standard library, listens only on loopback, and
requires no certificate installation. It supports HTTPS CONNECT tunnels rather
than plain HTTP forwarding or proxy authentication. Stop it with Ctrl-C, restore
**System Settings** in Mercury, and restart the app when testing is finished.

## Keyboard shortcuts

| Action | Shortcut |
|---|---|
| Play / pause | Space (in player windows, outside text fields) |
| Skip song | ⌘→ |
| Show Player | ⌘1 |
| Show Stations | ⌘2 |
| Show Song Info | ⌘3 |
| Compact / expand Player | ⇧⌘1 |
| Compact / expand Stations | ⇧⌘2 |
| Minimize Player | ⌘M |
| Settings | ⌘, |
| Quit | ⌘Q |

These are application shortcuts. System media keys and Control Center playback commands are also supported.

| Additional playback action | Shortcut |
|---|---|
| Like / dislike | ⇧⌘L / ⇧⌘D |
| Tired of This Song | ⇧⌘T |
| Volume up / down | ⌘↑ / ⌘↓ |
| Mute / unmute | ⇧⌘M |

## Service notes

Mercury Radio is an independent Pandora client and is not affiliated with or endorsed by Pandora. Playback depends on your account, region, and Pandora’s continued support for the client protocol.

References to Pandora use ordinary text. The project does not include Pandora
logos or wordmarks, whether displayed by the app or kept as unused assets.

The legacy Pandora partner profiles and protocol encryption keys adapted from
Hermes remain part of the client. They are shared protocol values, not a user's
Pandora password or private signing keys, and their inclusion does not establish
Pandora authorization. Users sign in with their own accounts; remembered logins
are stored in Apple Keychain.

The app uses `app.mercuryradio.MercuryRadio` on every supported platform.
The Mac identity is unchanged by target consolidation. Earlier development
iOS/tvOS builds used `.iOS`/`.tvOS` suffixes and are separate installations. Saved credentials and preferences
from earlier app identities are not migrated. Sign in again and reconfigure
preferences as needed. Existing credentials and app containers are not deleted.

Seeking, previous-track playback, replaying history, and offline downloads are not supported. These are not confirmed Hermes parity gaps.

Mac integrations include AppleScript playback/station queries, opt-in local song-change broadcasts, menu-bar title/artwork/status options, Dock playback controls, and HTTP(S)/SOCKS proxy overrides with optional audio proxying. Disliking a current song now requests fresh recommendations instead of playing through the previously fetched batch.

Last.fm authentication/scrobbling and loved-track sync are implemented behind **unconfigured API placeholders**. Sparkle signed updates are integrated but **inactive until a release feed and signing public key are configured**. Neither feature contacts placeholder services. See the [parity implementation and release setup](docs/hermes-parity-implementation.md) for configuration and remaining live validation.

If sign-in times out during development, check connectivity and any pending macOS Keychain or firewall prompt. See the [Pandora implementation notes](docs/pandora-native-investigation.md) for protocol and troubleshooting details.

## Development

The repository contains one multiplatform app target and its shared Swift code:

| Path | Purpose |
|---|---|
| `MercuryRadio/` | Mac interface, shared service, playback, credentials, and assets |
| `AppleApp/` | iOS/iPadOS, tvOS, and visionOS SwiftUI interface and manifests |
| `Tests/` | Offline protocol, service, player, and window checks |
| `scripts/` | Local builds/checks, icon rendering, and UI preview tools |
| `versions/` | App and shared-service version metadata |
| `docs/` | Architecture, design, and investigation notes |

Run the local regression checks:

```sh
scripts/check-pandora.sh
scripts/check-radio-service.sh
scripts/check-player.sh
scripts/check-stations.sh
scripts/check-panel-windows.sh
scripts/check-startup.sh
scripts/check-parity.sh
scripts/check-audio-proxy.sh
```

The fixture checks use sample data without a real Pandora account. Live playback and physical-device behavior require separate validation. GitHub Actions runs **manually**, through the **Apple apps** workflow; pushes do not automatically start hosted builds.

Further reading: [Architecture](docs/native-app-architecture.md) · [Versioning](docs/versioning.md) · [Hermes feature comparison](docs/hermes-feature-parity.md) · [Icon design](docs/design/README.md)

## License and third-party services

Mercury Radio's own code is available under the [MIT License](LICENSE). Although
the project itself is distributed free, the MIT license permits others to modify,
redistribute, and sell copies under its terms. Third-party components retain
their own licenses; see the bundled
[third-party notices](MercuryRadio/Resources/ThirdPartyNotices.txt).

The software license does not grant permission to access Pandora or Last.fm,
use their credentials or trademarks, or redistribute their content. Mercury
Radio is an independent project. Pandora's published terms restrict unauthorized
third-party clients, and Last.fm's commercial API use requires separate review.
Open-source availability does not establish service authorization. See the
[release audit](docs/open-source-release-audit.md) for scope and outstanding items.

## Acknowledgments

Mercury is the Roman counterpart of Hermes—a nod to the Mac client that inspired this project. The Pandora protocol implementation was adapted from the MIT-licensed Hermes source; its [license notice](MercuryRadio/Resources/Hermes-LICENSE.txt) is included in the app.

The macOS updater uses [Sparkle](https://github.com/sparkle-project/Sparkle).
Its [complete license and component notices](MercuryRadio/Resources/Sparkle-LICENSE.txt)
are included in the app.
