<p align="center">
  <img src="docs/design/mercury-default.png" width="112" alt="Mercury Radio app icon">
</p>

<h1 align="center">Mercury Radio</h1>

<p align="center">
  A native Pandora client for Mac.<br>
  Liquid Glass windows. Liquid-mercury controls. Your stations, close at hand.
</p>

<p align="center">
  <img src="docs/badges/macos.png" height="42" alt="Requires macOS 26 or later">
  <img src="docs/badges/swift.png" height="42" alt="Built with Swift 6">
  <img src="docs/badges/interface.png" height="42" alt="Native SwiftUI and AppKit interface">
  <img src="docs/badges/vibe-coded.png" height="42" alt="Vibe Coded — developed with AI assistance">
</p>

Mercury Radio brings Pandora to a small, focused desktop player with companion windows for your stations and song information. It connects directly to Pandora and takes inspiration from [Hermes](https://github.com/HermesApp/Hermes), without requiring Hermes to be installed or running.

**Unofficial, independent project:** Mercury Radio is not affiliated with,
endorsed by, or sponsored by Pandora. It is developed for personal listening
and protocol study. The project is distributed free, with no project advertising,
paid tiers, in-app purchases, or project fundraising. Its project domain is
`mercuryradio.app`. Open-source licensing does not grant permission to access
Pandora's service or use its content.

[Features](#features) · [Screenshots](#screenshots) · [Build and run](#build-and-run) · [Keyboard shortcuts](#keyboard-shortcuts) · [Development](#development)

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

### Listen

- Stream Pandora stations directly with native AVPlayer playback.
- Play, pause, skip, adjust volume, and give songs thumbs up or down.
- Click an already selected thumb to remove it. Thumbs down still skips immediately; undo it from Song Info/history without interrupting the next song.
- Use system media controls and Now Playing metadata, including album artwork.
- Snooze a song with **Tired of This Song**, without giving it a thumbs down.
- Choose High, Medium, or Low stream quality; subscriber accounts try the desktop profile with a fallback to the standard login.
- Optionally pause on screen lock/screensaver and resume after an interruption.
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
- Play your existing Shuffle/QuickMix station when it is available in your account.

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

- Optionally remember your Pandora login in **macOS Keychain**.
- Store listening history separately for each account.
- Keep passwords and login tokens out of preferences and the song-history archive.
- Stop playback and remove the saved app login when signing out.

## Platform status

| Platform | Xcode scheme | Status |
|---|---|---|
| macOS 26+ | `MercuryRadio` | Primary app; developed and tested on Mac |
| iOS / iPadOS 26+ | `MercuryRadioiOS` | Initial native interface; needs device testing and polish |
| tvOS 26+ | `MercuryRadiotvOS` | Initial native interface; needs device testing and polish |

All three visual apps share the Swift Pandora service and Apple playback code. There is no command-line client. Earlier cross-platform experiments are available in Git history.

## Build and run

You need a Mac running **macOS 26 or later**, Xcode with the macOS 26 SDK and Swift 6 support, and a Pandora account that can access the service in your region.

1. Clone the repository and open `MercuryRadio.xcodeproj`.
2. Select the **MercuryRadio** scheme and **My Mac**.
3. Build and run, then sign in to Pandora.
4. Choose whether to remember the login in Keychain, and double-click a station to play it.

For a local development build, configure your Apple development team in Xcode’s Signing & Capabilities settings, then run:

```sh
# Replace the placeholder with Mercury Radio's new repository URL when available.
git clone YOUR_MERCURYRADIO_REPOSITORY_URL MercuryRadio
cd MercuryRadio

xcodebuild -project MercuryRadio.xcodeproj \
  -scheme MercuryRadio -configuration Debug \
  -destination 'platform=macOS' \
  -derivedDataPath build build

open "build/Build/Products/Debug/Mercury Radio.app"
```

Use code signing for the app you run: macOS needs its signed bundle identity for features such as notification permission requests. `CODE_SIGNING_ALLOWED=NO` can be used for compile-only checks in a separate derived-data directory, but those bundles should not replace the signed app used for testing.

To build the initial iPhone/iPad or Apple TV app, select its scheme and a matching simulator or configured device. Device builds require an Apple signing configuration.

The first Mac build resolves the official Sparkle package for signed software updates. Release-feed configuration is documented in the [parity implementation notes](docs/hermes-parity-implementation.md).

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
are stored in macOS Keychain.

The independent app identity uses `app.mercuryradio.MercuryRadio` on Mac, with
`.iOS` and `.tvOS` suffixes for the other apps. Saved credentials and preferences
from earlier app identities are not migrated. Sign in again and reconfigure
preferences as needed. Existing credentials and app containers are not deleted.

Seeking, previous-track playback, replaying history, and offline downloads are not supported. These are not confirmed Hermes parity gaps.

Mac integrations include AppleScript playback/station queries, opt-in local song-change broadcasts, menu-bar title/artwork/status options, Dock playback controls, and HTTP(S)/SOCKS proxy overrides with optional audio proxying. Disliking a current song now requests fresh recommendations instead of playing through the previously fetched batch.

Last.fm authentication/scrobbling and loved-track sync are implemented behind **unconfigured API placeholders**. Sparkle signed updates are integrated but **inactive until a release feed and signing public key are configured**. Neither feature contacts placeholder services. See the [parity implementation and release setup](docs/hermes-parity-implementation.md) for configuration and remaining live validation.

If sign-in times out during development, check connectivity and any pending macOS Keychain or firewall prompt. See the [Pandora implementation notes](docs/pandora-native-investigation.md) for protocol and troubleshooting details.

## Development

The repository contains the native visual apps and their shared Swift code:

| Path | Purpose |
|---|---|
| `MercuryRadio/` | Mac interface, shared service, playback, credentials, and assets |
| `AppleApp/` | Initial iOS/iPadOS and tvOS interfaces and manifests |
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
