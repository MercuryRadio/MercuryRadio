# Apple app boundaries

Mercury Radio is a Swift app for Apple's ecosystem. The active targets are macOS, iOS/iPadOS, and tvOS. The repository contains the shared Swift service and its Apple clients. The retired Windows/Linux/Android experiment and its Rust, C ABI, .NET and Qt implementations are available only in Git history.

## Shared Swift service

`MercuryRadio/Pandora/PandoraClient.swift` owns Foundation models, Pandora JSON requests/responses, CommonCrypto legacy encryption, in-memory authentication, and ephemeral URLSession transport. HTTPS, redirect rejection, bounded timeouts, transient reconnect rules, and cancellation remain as in the original Swift client. Hermes's MIT license is retained.

`MercuryRadio/Services/RadioSession.swift` owns login/station/session state, song queues, fifteen-minute queue expiry, feedback, and cancellation generations. It emits state snapshots and play/stop/login/error events. It has no UI, audio device, Keychain, or preference dependency. Tests supply fake API responses and a controlled clock. Canceled or superseded requests cannot publish stale state or save credentials.

All clients compile these same Swift source files. This simple arrangement avoids separate libraries, wrappers, or synchronization of copied service code.

## Apple playback and presentation

`MercuryRadio/Audio/AudioPlayback.swift` and `AVPlayerPlayback.swift` provide native streaming playback. iOS/iPadOS and tvOS activate a playback audio session; their app manifests enable background audio. The existing Mac implementation stays native AVPlayer.

`MercuryRadio/Player/PlayerModel.swift` connects service events to audio, Keychain, preferences, and observable UI state. `PandoraCredentials.swift` uses the `app.mercuryradio.MercuryRadio.Pandora` Keychain service. The Mac bundle uses `app.mercuryradio.MercuryRadio`; earlier app identities' logins and preferences are not migrated. Explicit sign-out deletes a saved visual-app login; session expiry does not. The native Mac windows, settings, resizing, and docking remain in their existing SwiftUI/AppKit files.

`AppleApp/MercuryRadioAppleApp.swift` supplies the initial touch interface for iPhone/iPad and the initial focus/remote interface for Apple TV. Xcode's `MercuryRadioiOS` target supports both phone and tablet; `MercuryRadiotvOS` supports Apple TV. They compile shared service, player, audio, and credential sources directly. These targets are a starting point, not a claim of device or App Store readiness.

## Verification

Use `scripts/check-pandora.sh`, `check-radio-service.sh`, `check-player.sh`, `check-media.sh`, and the existing Mac station/window/startup checks. The manually triggered Apple CI workflow builds all three visual targets and runs Swift checks; code pushes do not automatically consume hosted runner minutes.

The Mac build and fixture suite establish regression coverage. Simulator/device builds establish compilation only. Live login, physical-device playback, background/lock-screen behavior, interruptions, AirPlay, touch navigation, TV focus/remote navigation, app icons, signing and distribution need separate validation before an Apple mobile/TV release.

Playback configuration follows [Apple’s media playback guidance](https://developer.apple.com/documentation/avfoundation/configuring-your-app-for-media-playback).

## MercuryRadio identity cleanup (2026-10-22)

The Xcode project, shared schemes, targets and main source directory are named MercuryRadio, MercuryRadioiOS and MercuryRadiotvOS as appropriate. Mac and Apple entry-point source files and the Mac entitlements filename follow that identity. The displayed app and Mac executable remain “Mercury Radio.” The Mac Swift module is explicitly MercuryRadio. Build/test/icon scripts and manual CI use the renamed paths and schemes.

The October 22 cleanup renamed the app's source paths and schemes. Its build and fixture results below describe that earlier checkpoint.

Validation: Xcode lists exactly the three renamed targets/schemes; Mac, generic iOS/iPadOS simulator and generic tvOS simulator builds succeeded, and all 662 native regression checks passed using the renamed source paths. Built Info.plists confirm the Mac, .iOS and .tvOS bundle identifiers. The desktop inspection tool still resolves the app to the old registered identity and could not launch/inspect the fresh login window; no live sign-in was attempted.

## Independent project identity (2026-10-26)

The current bundle identifiers are `app.mercuryradio.MercuryRadio`,
`app.mercuryradio.MercuryRadio.iOS`, and `app.mercuryradio.MercuryRadio.tvOS`.
Pandora and Last.fm Keychain services use the same base with `.Pandora` and
`.LastFM` suffixes. Opt-in local song-change broadcasts use
`app.mercuryradio.MercuryRadio.songChanged`; the UI fixture bundle uses
`app.mercuryradio.MercuryUIPreview`.

This change does not read, migrate, or delete earlier Keychain items or app
containers. Users sign in again under the new identity. Sandboxed preferences,
listening history, resume checkpoints, and notification permissions belong to
the new app identity and do not automatically carry over. The app's display name
remains Mercury Radio. Hermes-derived protocol credentials and encryption keys
are unchanged. All bundled Pandora logos and wordmarks have been removed,
including unused assets. References to Pandora use ordinary text; visual
placeholders use Mercury's own artwork or generic system symbols.

Validation: Release compilation passed for macOS and generic iOS/tvOS
simulators with signing disabled, and the built manifests confirm all three
new bundle identifiers. The 132 protocol, 62 player, 58 Hermes parity, and
132 startup-flow fixture checks passed. The Mac app includes all four license
and notice files byte-for-byte from source. The Pandora client and the Hermes
and Sparkle license files are unchanged. These checks do not establish live
login, signing/notarization, notification permission, or device playback under
the new identity.


## Rating toggles and explicit audio shutdown (2026-10-26)

Repeated thumbs-up/down actions now remove the selected feedback through
`station.deleteFeedback`, using the receipt returned by `station.addFeedback`.
The optional feedback ID is kept with the song's history/resume metadata; older
archives without it remain readable. Playlist ratings and old history resolve a
unique matching artist/title in the original station's corresponding feedback
list. Missing or ambiguous matches report an error rather than deleting another
song's feedback. Successful changes update the visible rating, history, and
resume checkpoint; failed writes leave the rating intact. Thumbs down retains
immediate skipping, with undo available from Song Info/history.

On Mac termination, Mercury unregisters its media-command targets and observers,
clears its Now Playing metadata, captures the final playback position, cancels
outstanding requests, and releases its AVPlayer item and observers. App volume
remains local to AVPlayer; shutdown never writes system device volume or mute.
The iOS/tvOS audio adapter deactivates its own session with notification to other
sessions when explicitly shut down.

Validation: 133 protocol, 103 service, 65 player, 58 parity, and 132 startup checks
passed. Muted production audio probes through loopback HTTP and SOCKS5 proxies
verified repeated shutdown, continued independent playback, and unchanged
readable device/volume/mute state. Signed Mac Debug and unsigned iOS/tvOS
simulator builds passed. These tests do not reproduce a live Discord call; that
reported symptom still needs verification using the updated app.

The Discord report was later narrowed to Pause as well as Quit, affecting embedded
media as well as voice. Opening Discord's audio settings restores sound. See
[audio routing investigation](audio-routing-investigation.md) for the bounded,
read-only diagnostic and the remaining reproduction requirements.
