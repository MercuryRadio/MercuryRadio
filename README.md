<p align="center">
  <img src="docs/design/mercury-default.png" width="112" alt="Mercury Radio app icon">
</p>

<h1 align="center">Mercury Radio</h1>

<p align="center">
  A native multiplatform Pandora client for Apple devices.<br>
  Album artwork, ambient color, and native glass controls.
</p>

<p align="center">
  <img src="docs/badges/macos.png" height="42" alt="Requires macOS 26 or later">
  <img src="docs/badges/swift.png" height="42" alt="Built with Swift 6">
  <img src="docs/badges/interface.png" height="42" alt="Native SwiftUI and AppKit interface">
  <img src="docs/badges/vibe-coded.png" height="42" alt="Vibe Coded — developed with AI assistance">
</p>

**1.3.0 · Source-only release** · [Download source](https://github.com/MercuryRadio/MercuryRadio/archive/refs/tags/v1.3.0.zip) · [Build instructions](#build-and-run) · [Release notes](docs/release-1.3.0.md)

Build Mercury Radio on your own Mac using Xcode. This release includes the source code and tests. There’s no prebuilt app or installer.

| Platform | What to expect in 1.3.0 |
| --- | --- |
| Mac | Full player, collapsible station sidebar, and mini-player |
| iPhone and iPad | Touch controls, full album artwork, and the same station creation options as Mac |
| Apple TV and Apple Vision Pro | Experimental support with limited device testing and unfinished app icons |

On Mac, iPhone, and iPad, choose **+** in **Stations** to search by artist or song or browse genres. The background adapts to pale covers so the controls stay readable without changing the artwork.

**[CarPlay](#carplay-iphone) is built in and off by default.** To enable it, your Apple developer team needs CarPlay Audio approval. Sign the iPhone app with the matching entitlement and provisioning profile.

**Pandora access** requires your own account. Mercury Radio connects directly to Pandora. This project has no documented authorization from Pandora, and using it may put your account at risk. See [service notes](#service-notes).

**Based on Hermes:** Mercury Radio is a modernized fork of the open-source [Hermes Pandora app](https://github.com/HermesApp/Hermes). We adapted Hermes’s
Pandora protocol code to Swift and rebuilt the interface with SwiftUI and AppKit to run on current Apple operating systems. The app targets macOS 26 and later, with initial iOS/iPadOS, tvOS, and visionOS support in the same multiplatform target. The original Hermes authors’ copyright and MIT license notices are preserved in this project.

**Unofficial, independent project:** Mercury Radio is not affiliated with, endorsed by, or sponsored by Pandora. The project is distributed free, with no project advertising, paid tiers, in-app purchases, or project fundraising. Open-source licensing does not grant permission to access Pandora's service or use its content. This project was created for personal use and educational
purposes only. Your use of Pandora through this application remains subject to [Pandora’s Terms of Use](https://www.pandora.com/legal). You are responsible for all activity on your Pandora account and use this application at your own risk. To the fullest extent permitted by applicable law, the project's author and contributors disclaim liability for account activity or any loss, restriction, suspension, or termination resulting from use of this application.

[Features](#features) · [Screenshots](#screenshots) · [Build and run](#build-and-run) · [Keyboard shortcuts](#keyboard-shortcuts) · [Development](#development) · [Changelog](CHANGELOG.md)

## Screenshots

![Mac main window with Stations sidebar](docs/screenshots/desktop-dark.png)

*Stations, artwork, and persistent playback controls in one fixed-size Mac window.*

![History and inline song details](docs/screenshots/desktop-history.png)

*Browse song details without interrupting playback.*

![Dedicated Mac mini-player](docs/screenshots/desktop-mini.png)

*The mini-player shares the current song and volume with the main window.*

Screenshots are offline renders with fictional music data and placeholder artwork.
They verify layout, not live Pandora playback.

## Features

The player fits the entire cover and samples its colors for ambient lighting.
Mac, iPhone, iPad, and Apple TV use Liquid Glass. Apple Vision Pro uses native
spatial glass. On TV and Vision Pro, the station browser sits beside a player
with transport controls, ratings, album and artist details, and elapsed time.
A winged note stands in for missing artwork.

iPad has one side panel with **Stations** and **Song History** tabs beside the
main player. Choose **Settings → iPad Layout → Panel position** to place it on
the left or right; the choice is remembered on that device. When playback controls
hide, the glass panel smoothly collapses so the album artwork expands and centers.
Showing the controls restores the panel only if it was open before; a manually
closed panel stays closed. The sidebar button also collapses or expands the panel;
use its tabs to switch between stations and history. The switcher occupies a
fixed top row; list content scrolls only below it. In narrow iPad windows,
the panel opens as a sheet with a Done button.
On iPhone, horizontal native tabs switch between **Player**, **Stations**, and
**Song History**. Portrait uses the system-managed bottom bar. Landscape places
Apple’s native tab bar at the bottom right; choose **Settings → iPhone Layout →
Landscape tab bar** to choose Left, Center, or Right. Landscape tab icons and
labels sit side by side; portrait keeps labels below the icons. The landscape
bar grows with the system text size, and tab navigation hides while Settings is
open. Each tab keeps its own navigation, and selecting or creating a station
returns to Player. Tabs remain available when playback overlays hide.
The album-color ambient background continues across Stations and Song History,
updating as songs change. Translucent station and history rows let those colors
show through the lists.
Both iPhone and iPad fit the complete album cover to the available canvas in
portrait or landscape, with album-color ambient light filling the surrounding
space. Playback controls and song information float above it
using native Liquid Glass. The player header and controls fade together.
Loading status stays in the progress area,
and reserved metadata lines keep playback controls steady as songs load.
Controls fade after five seconds of inactivity during
playback. Tap the album artwork outside the controls to hide or restore them; sidebar
touches and scrolling keep the interface visible. Using a
control restarts the countdown. Automatic hiding is disabled while paused or
loading, and when VoiceOver is enabled. Album-derived
ambient colors drift in soft, noticeable pools around the artwork; Reduce Motion keeps the
background still.

On Mac, iPhone, and iPad, choose **+** in **Stations** to open **Add Station**.
Choose **Artists and Songs** to search Pandora or **Genres** to browse and
filter its catalog. Select a result, then click **Add Station** on Mac or tap
the checkmark on iPhone or iPad to create it and start playback. Cancelling
leaves your station list unchanged.

**Find a station** filters stations you already have. On iPhone and iPad,
pull down in **Stations** to reveal the field. Swipe left on a station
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
- iPhone and iPad save playback when leaving the active app. After saved-login
  sign-in, a station left playing resumes automatically; expired streams fetch
  fresh music from that station. Backgrounding does not itself pause playback.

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

- Browse **Stations** and **History** in a collapsible sidebar within the main window.
- Search stations or songs directly from the sidebar; station creation and editing remain available.
- Read song details, lyrics, and artist biographies beside your browsing list.
- Keep playback, ratings, and progress visible in the right pane while browsing; the sidebar extends to the bottom of the window.
- Switch to the dedicated **Mini Player** with the toolbar button or **⇧⌘1**.
  Returning to the main window retains the browsing selection and sidebar state.
- Use native Mac close and minimize controls; the main window has a fixed size.
- Keep the app **Always on Top** from the View menu.
- Restore window position and sidebar choices between launches.
- Use **Reset Window Position and Sidebar** in Settings → General to center the windows and show Stations.

The main window is fixed at **640 × 680 points**, with a collapsible 240-point sidebar.
Album artwork expands into the available player area while keeping the complete, uncropped cover.
The title bar reads “Now Playing [Station Name]”. Both players have a top-right
group with the main/mini-player toggle, song information, and volume buttons.
Click Volume to expand its slider over the other two actions; click it again or
press Escape while adjusting volume to collapse it. The animation respects Reduce Motion.
The player options are available in the Mac menu bar: View for Always on Top,
Window for navigation and Mini Player, Playback for song actions and Pandora links,
and Account for sign-out. Settings remains in the app menu.

Centered playback controls sit above a compact song information card. Title,
artist, album, and progress appear once in that card; the artwork canvas has no
duplicate metadata or thumbnail.

Artwork colors form slowly drifting ambient light across the entire Mac window,
including its sidebar and title bar, and behind the mini-player,
using the same palette sampling and motion as iPad. The Mac limits the brightness
of the background in dark mode and lifts dark colors in light mode to keep
controls readable. The cover itself retains its original colors. Colors dissolve between songs.
Hidden or fully covered windows pause the effect. Reduce Motion keeps it still;
Reduce Transparency and increased contrast replace it with the system background.
The lyrics and song information reader stays transparent so the same ambient light
continues behind its text and controls.

The info button (or **⌘I**) switches the artwork area to a persistent reading
view with **Artist** and **Lyrics** tabs. Artist opens by default; both use a
selectable, manually scrollable reading area, with attribution when supplied.
The reader keeps its position while paused and remains open across song changes,
loading the new song’s information and returning its text to the top. Playback
controls and the song card stay visible; volume remains available in the toolbar. The sidebar stays on its chosen
tab. Click the info button again, use **Artwork**, or press **Escape** to return.
Lyrics are plain text; synchronized timing and highlighting are not provided.
The mini-player occupies **400 × 200 points**, with larger artwork on the left
and song text above compact playback controls on the right. The station name
appears in its title bar, and artwork is vertically centered below the toolbar. Old companion-window frames are
left intact in preferences; the redesign uses separate layout keys.

### Choose how Mercury appears

Mac Settings → **Appearance** groups app visibility, menu bar, and Dock options.
Keyboard shortcuts have a separate **Shortcuts** tab.

- Show Mercury Radio in the **Dock**, **menu bar**, or **both**.
- Control playback and ratings from the menu bar, change stations through a submenu, or return to Stations and History in the main window.
- Enjoy native Mac windows and standard Apple playback buttons.
- Follow macOS light/dark appearance, system accent overrides, and accessibility preferences.

On iPhone and iPad, tap **ⓘ** in the player's song card for full song
details, lyrics, and artist
information when available. Tap **Done**
to return to playback. Lyrics are currently plain text, without synchronized timing.
On iPhone and iPad, playback follows the system volume for the current audio
output. Adjust it with the hardware buttons or Control Center. The Mac has its
own app volume control.
Use the audio-output/AirPlay button in the player header on iPhone or iPad to
choose the device speaker, connected Bluetooth headphones, or an available AirPlay
receiver. Google Cast is not included. The player header shows the selected station.
Temporary stream/network failures retry automatically up to three times after
2, 5, and 10 seconds, retaining the current song position. Buffering gets a
20-second grace period; recovery is limited to 60 seconds after the first failure.
Pause, Skip, switching stations, and shutdown cancel pending retries.

### Keep your login and history local

- Optionally remember your Pandora login in **Apple Keychain**. On iPhone and iPad,
  Mercury automatically tries that saved login once per app launch. If sign-in
  fails or you cancel it, you can sign in manually; signing out removes the saved login.
- Store listening history separately for each account.
- In CloudKit-enabled builds, optionally sync the last-played station, playing/paused intent, and newest 500
  history entries between Mac, iPhone, and iPad. **Off by default on every device**;
  enable **Sync listening activity with iCloud** in Settings → Listening Activity
  (Mac: Settings → General). Both devices need the same iCloud and Pandora accounts.
  Existing sync preferences are preserved. At sign-in, with autoplay enabled,
  Mercury checks the latest station before restoring playback (up to five seconds).
  A paused station stays paused; a different station fetches fresh audio. Sync
  never switches stations during active listening. Offline startup uses cached
  station metadata or the local playback checkpoint. Both devices need this update;
  existing history-only builds do not publish last-station selections.
- Turning sync off keeps local history and leaves previously synced iCloud data
  in place. Playback and local history continue working without iCloud.
- Developer setup and two-device validation: [iCloud history sync](docs/icloud-history.md).
- Keep passwords and login tokens out of preferences and the song-history archive.
- Stop playback and remove the saved app login when signing out.

## Platform status

| Platform | Xcode target / scheme | Status |
|---|---|---|
| macOS 26+ | `MercuryRadio` | Existing native Mac interface and integrations |
| iOS / iPadOS 26+ | `MercuryRadio` | Artwork player, stations, history, and audio routes |
| tvOS 26+ | `MercuryRadio` | Remote navigation and artwork player |
| visionOS 26+ | `MercuryRadio` | Split view with spatial glass and artwork player |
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

1. Unzip the source download or clone the repository, then open `MercuryRadio.xcodeproj`.
2. Select the **MercuryRadio** scheme and **My Mac**. Choose your signing team or Sign to Run Locally under Signing & Capabilities.
3. Build and run, then sign in to Pandora.
4. Choose whether to remember the login in Keychain, and double-click a station to play it.

For a local development build, configure your Apple development team in Xcode’s Signing & Capabilities settings, then run:

```sh
git clone --branch v1.3.0 https://github.com/MercuryRadio/MercuryRadio.git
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
The screenshots show the Mac interface. See [optional signing settings](docs/release-1.3.0.md#optional-capabilities) for CloudKit and CarPlay.

Xcode resolves the official Sparkle package for signed Mac software updates; its framework is linked only on macOS. Release-feed configuration is documented in the [parity implementation notes](docs/hermes-parity-implementation.md).

## CarPlay (iPhone)

The CarPlay audio interface is implemented and ready to use in a properly signed
iPhone build. It supports station browsing, sorting and refresh, Now Playing
artwork and song details, play/pause, skip, and thumbs up/down. The phone and
car share one playback session.

### Enable CarPlay for your build

The public checkout leaves CarPlay off. You can still use Mercury Radio on
your iPhone without CarPlay approval.

1. Confirm that Apple has approved [CarPlay Audio](https://developer.apple.com/carplay/)
   for your developer team. Enable the capability for your App ID and use a
   provisioning profile that includes `com.apple.developer.carplay-audio`.
   If needed, [request access from Apple](https://developer.apple.com/contact/carplay/).
2. In `versions/Local.xcconfig`, set
   `MERCURY_IOS_ENTITLEMENTS = AppleApp/CarPlay.entitlements`. This file is
   ignored by Git. The supplied entitlement file also requests CloudKit.
   If you only have CarPlay approval, make a local copy of the entitlement file,
   keep only the CarPlay Audio key set to true, and point the setting to that copy.
   For both capabilities, see [optional signing settings](docs/release-1.3.0.md#optional-capabilities).
3. Select your team and matching bundle identifier in Xcode, then build and
   install on your iPhone. Sign in to Pandora on the phone before connecting
   to CarPlay.

Choose **Remember login in Keychain** to let Mercury sign in when launched
from the car. After restarting your iPhone, unlock it once before using saved
credentials. Account setup and station management stay on the phone.

See [CarPlay implementation and testing](docs/carplay.md) for the verification
checklist and troubleshooting.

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

## Mac redesign preview and checks

Build an offline preview with `bash scripts/preview-ui.sh`, then open the printed
app path. It uses fictional stations, an in-memory service, and silent audio.
It does not load saved credentials or connect to Pandora. The Preview menu
provides shortcuts for Now Playing, Stations, History, the sidebar, and Mini Player.

Run `bash scripts/check-startup.sh` for window restoration and navigation checks,
`bash scripts/check-parity.sh` for playback/integration regression checks, and
`bash scripts/check-desktop-layout.sh` for hidden-window layout renders. The last
command writes ten fixture images to `/tmp/mercury-desktop-renders` by default;
pass a directory path to choose another output location.

The Mac build and offline checks do not establish live Pandora playback or
interactive accessibility. On an unlocked Mac, review sidebar toggling, station
editing, artwork previews, native tiling, keyboard focus, VoiceOver, Increase
Contrast, and Reduce Transparency before release. Native glass and table row
appearance in hidden-window renders can differ from active windows.

## Keyboard shortcuts

| Action | Shortcut |
|---|---|
| Play / pause | Space (in player windows, outside text fields) |
| Skip song | ⌘→ |
| Now Playing | ⌘1 |
| Read song information / show artwork | ⌘I |
| Return from reading to artwork | Escape |
| Show Stations | ⌘2 |
| Song History | ⌘3 |
| Main window / Mini Player | ⇧⌘1 |
| Toggle sidebar | ⌃⌘S |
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
