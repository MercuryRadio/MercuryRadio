# Apple app boundaries

Mercury Radio is a Swift app for Apple's ecosystem. One `MercuryRadio` target supports native macOS, iOS/iPadOS, tvOS, and visionOS. The repository contains the shared Swift service and its Apple clients. Retired Windows/Linux/Android, Rust, C ABI, .NET, and Qt experiments are not included in this fresh repository history.

## Shared Swift service

`MercuryRadio/Pandora/PandoraClient.swift` owns Foundation models, Pandora JSON requests/responses, CommonCrypto legacy encryption, in-memory authentication, and ephemeral URLSession transport. HTTPS, redirect rejection, bounded timeouts, transient reconnect rules, and cancellation remain as in the original Swift client. Hermes's MIT license is retained.

`MercuryRadio/Services/RadioSession.swift` owns login/station/session state, song queues, fifteen-minute queue expiry, feedback, and cancellation generations. It emits state snapshots and play/stop/login/error events. It has no UI, audio device, Keychain, or preference dependency. Tests supply fake API responses and a controlled clock. Canceled or superseded requests cannot publish stale state or save credentials.

All clients compile these same Swift source files. This simple arrangement avoids separate libraries, wrappers, or synchronization of copied service code.

## Apple playback and presentation

`MercuryRadio/Audio/AudioPlayback.swift` and `AVPlayerPlayback.swift` provide native streaming playback. iOS/iPadOS, tvOS, and visionOS activate a playback audio session; their app manifests enable background audio. The existing Mac implementation stays native AVPlayer.

`MercuryRadio/Player/PlayerModel.swift` connects service events to audio, Keychain, preferences, and observable UI state. `PandoraCredentials.swift` uses the `app.mercuryradio.MercuryRadio.Pandora` Keychain service. The Mac bundle uses `app.mercuryradio.MercuryRadio`; earlier app identities' logins and preferences are not migrated. Explicit sign-out deletes a saved visual-app login; session expiry does not. The native Mac windows, settings, resizing, and docking remain in their existing SwiftUI/AppKit files.

`AppleApp/MercuryRadioAppleApp.swift` supplies the initial touch interface for iPhone/iPad and the initial focus/remote interface for Apple TV. The single `MercuryRadio` target selects this entry point on iOS, tvOS, and visionOS through source platform filters. It selects the existing `MercuryRadioApp.swift` entry point on macOS. Shared service, player, audio, and credential sources compile on every destination. The non-Mac interface is a starting point, not a claim of device or App Store readiness.

## Verification

Use `scripts/check-pandora.sh`, `check-radio-service.sh`, `check-player.sh`, `check-media.sh`, and the existing Mac station/window/startup checks. The manually triggered Apple CI workflow builds the one target for all four platform families and runs Swift checks; code pushes do not automatically consume hosted runner minutes.

The Mac build and fixture suite establish regression coverage. Simulator/device builds establish compilation only. Live login, physical-device playback, background/lock-screen behavior, interruptions, AirPlay, touch navigation, TV focus/remote navigation, app icons, signing and distribution need separate validation before a non-Mac release.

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

## One multiplatform target (2026-10-26)

The existing Mac target and product identity are retained. Explicit source and
resource platform filters replace the former folder-synchronized Mac membership
and separate iOS/tvOS targets. The native Mac interface files are unchanged;
AppKit, Sparkle linking, AppleScript, Last.fm resources, Mac icons, entitlements,
sandbox, and hardened runtime settings remain scoped to macOS. Mac Catalyst and
Designed for iPad compatibility modes are disabled.

The same target uses the existing Apple SwiftUI interface on iPhone/iPad and
Apple TV, plus a native windowed visionOS destination. The audio session's
playback activation/deactivation now includes visionOS. All platforms use one
bundle ID (`app.mercuryradio.MercuryRadio`), one scheme (`MercuryRadio`), one app
version (1.0.0), and one build number (1). Former suffixed iOS/tvOS development
installations are not migrated. watchOS remains a separate planned companion.

The manual CI workflow uses the same scheme with Mac, iOS Simulator, tvOS
Simulator, and visionOS Simulator destinations. Non-Mac icons, physical-device
playback, login, background behavior, and distribution need separate validation.
Earlier three-target names and version numbers in dated sections above describe
historical checkpoints rather than the current project.

Validation: Xcode 27.1 lists exactly one target and scheme. The signed Mac Debug
build and unsigned iOS/iPadOS, tvOS, and visionOS simulator builds passed using
that scheme. Built manifests confirm the shared bundle ID, version 1.0.0, build
1, deployment minimums, and correct device families. Every platform includes
all four license/notice files byte-for-byte; Sparkle is linked only on Mac. Mac
AppleScript, Last.fm resources, app icon, strict signature verification, sandbox,
and network entitlement checks passed. Existing Mac UI/integration sources are
byte-for-byte unchanged; only the shared audio adapter's visionOS compilation
conditions changed. The 133 protocol, 103 session, 65 player, 53 docking, 226
hidden panel-window, 58 integration, and 132 startup checks passed (770 total),
as did the HTTP/SOCKS muted Pause/Shutdown isolation probes.

The existing standalone window-check script lacked source dependencies for its
current keyboard handler. Its compilation inputs now match the other Mac
integration checks; the app's window implementation did not change. New source
files use explicit Xcode target membership and platform filters rather than
implicit synchronized-folder membership.

## macOS compatibility audit (2026-11-09)

The Mac source was reviewed for private selectors and classes, copied system
control cells, framework view-hierarchy assumptions, native callbacks, and
hardcoded OS integration names. The previous green-button crash came from
putting an AppKit-private zoom cell into a plain NSButton. Its replacement uses
public NSButton input handling and app-owned drawing. The other custom cell is
an app-defined NSSliderCell subclass that overrides the documented drawBar
extension point; it does not copy an internal system subclass.

Scrollbar replacement now uses NSScrollView.verticalScroller to establish its
own target/action, rather than transplanting callbacks from the old control.
Styling searches for public NSScrollView types, with no private class names or
fixed subview positions. If SwiftUI changes which scroll views it exposes,
custom styling may disappear; native scrolling remains the intended fallback.

The undocumented lock/screensaver hooks were subsequently removed. Optional
pause triggers now observe the documented NSWorkspace display-sleep/wake and
user-session switch notifications; system sleep/wake remains unconditional.
Display sleep is not a screen-lock or screensaver signal, and user-session
switching is not switching apps. The new options default off and use new
preference keys rather than silently migrating the retired trigger preferences.
Automatic resume still requires that Mercury paused playback, every overlapping
interruption has ended, and no manual action changed playback. Stop invalidates
queued notifications and clears automatic-resume state.

Settings buttons now resolve System Settings through Launch Services and use
NSWorkspace.openApplication. They show directions to Appearance or Notifications
rather than using undocumented pane URLs. Failure to launch is reported with
instructions to open the app through the Apple menu.

Hidden panel checks exercise the compact button, both scroller styles, scroller
callback ownership and position synchronization, and both native volume-slider
sizes. Startup and Mac integration fixture suites cover window restoration,
media callbacks, and interruption policy. These checks and a successful build on
macOS 27.2 cannot guarantee compatibility with future system releases. Test
launch, window controls, scrolling, menus, settings, and playback after OS updates.
