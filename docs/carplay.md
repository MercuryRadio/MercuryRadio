# CarPlay implementation and testing

## Scope

`AppleApp/MercuryCarPlay.swift` compiles only for iOS in the existing
`MercuryRadio` target. No separate app target or forked playback engine is added.
The phone's SwiftUI entry point and `MercuryCarPlaySceneDelegate` resolve the
same process-wide `IOSPlaybackCoordinator.shared.player`. The iOS manifest
registers `CPTemplateApplicationScene` using the audio scene role. iOS automatic
scene-manifest generation is disabled so Xcode does not replace that explicit
registration with an empty generated configuration. SwiftUI continues to manage
the ordinary phone window.

The scene uses Apple's station-list and Now Playing templates. Transport
commands are registered with `MPRemoteCommandCenter`; song metadata and artwork
are published with `MPNowPlayingInfoCenter`, also supporting iOS system media
controls. Previous-track and seeking commands remain disabled. Ratings retain
the shared player's toggle/immediate-skip semantics.

A car launch initializes the shared player even if no phone window opens. Once
the station root has been presented successfully, it requests the same one-time
saved-Keychain login used by the phone. If protected data is unavailable, it waits
for the supported unlock notification without consuming that attempt. Missing
or rejected saved credentials require phone sign-in; login fields remain on the
phone. Successful login follows the existing autoplay-last-station preference.
Station selections open Now Playing only after playback starts. The selected account revision and manual playback revision
invalidate stale pending transitions. Choosing the current station reuses the
current stream. Errors appear in the stations list and can be retried through a
new selection; login fields and account management remain on the phone.

The Stations screen has a Sort button with Name A–Z, Name Z–A, Newest Added,
Oldest Added, and Recently Played. These use the same sorting implementation
as the Mac app. The chosen order is remembered on this device and shared with
the iPhone Stations screen, which has a sort menu beside Refresh. Changing the
order does not select a station or restart playback.

The scene releases its subscriptions/templates on display disconnect without
stopping the phone's player. Audio routing is left to the system. Artwork loads
are canceled when the song/account changes and cannot republish a signed-out
song. The shared service's account/cancellation protections remain in force.

## Entitlement and signing

CarPlay audio access is an Apple-managed capability. Apple approval has now
been reported for this app. The public checkout leaves managed entitlements off. Provisioned builds can select
`AppleApp/CarPlay.entitlements` through `MERCURY_IOS_ENTITLEMENTS`, including
`com.apple.developer.carplay-audio` and the existing iCloud history container.
The Mac retains its own entitlements.

The app identifier and provisioning profile must also include the approved
CarPlay capability. Signing out of Xcode is normally unnecessary: use automatic
signing, enable the granted capability for the app identifier if needed, and
refresh or regenerate the profile if Xcode still has an older copy.

`UIBackgroundModes` already includes `audio`; the shared AVPlayer adapter uses
a playback audio session. The new iOS media control layer does not change device
volume, request microphone capture, or override the output route.

## Verification

With an iPhone/iPad simulator already booted, run:

```sh
scripts/check-carplay.sh
# Or specify one iOS simulator when multiple devices are booted:
scripts/check-carplay.sh IOS_SIMULATOR_UUID
```

These integration checks use fake API/audio and temporary preferences. They
verify Now Playing publication, pause/resume without another stream, rating
state, disabled unsupported commands, and sign-out/account-change cleanup.
They never sign in to Pandora, read Keychain, play real audio, or require a
CarPlay entitlement. They do not establish CarPlay template rendering, vehicle
operation, steering-wheel event delivery, or entitlement approval.

## Interactive test setup

For Xcode 27.2 Device Hub, Apple's release notes state that CarPlay needs a
**physical iPhone connected by USB**; iOS Simulator cannot provide that CarPlay
connection. A simulator build can validate compilation and the built scene
manifest, but cannot validate this interactive connection.

1. Connect and unlock a physical iPhone by USB; complete Trust/Developer Mode
   prompts on the phone if needed.
2. Select that iPhone as the Xcode run destination, then build and run Mercury
   Radio. Automatic signing must produce a profile with CarPlay audio and iCloud.
3. Select the physical phone in Device Hub and use its CarPlay controls to open
   the CarPlay Simulator. A real vehicle provides the final integration test.

References:
- https://developer.apple.com/documentation/xcode-release-notes/xcode-27_2-release-notes
- https://developer.apple.com/help/account/reference/provisioning-with-managed-capabilities/

Validate:

- Car connection while signed out, signed in, and already playing; no automatic
  sign-in or playback merely because a display attached.
- Station selection/refresh, loading and network errors, and Now Playing only
  after actual playback; selecting the current station preserves its stream.
- Play/pause/skip from both screens, system media controls, and steering wheel;
  thumbs-up toggles and immediate-skip thumbs down.
- Account changes or manual playback changes during a pending station request.
- Device lock/background playback, phone/Siri interruptions, reconnects, output
  routing, and display disconnect while phone playback continues appropriately.
- Artwork, text, focus/touch layouts, and app icon on the actual car display.

The manual CI workflow also runs `scripts/check-carplay-manifest.py` on the
built iOS app to catch missing scene registrations after plist generation.
Full CarPlay simulator and physical-device validation remain outstanding.

## Current validation (2026-11-06)

Signed Mac Debug and unsigned iOS/iPadOS, tvOS, and visionOS simulator builds
passed. The iOS built-manifest check confirmed the CarPlay scene/delegate and
background audio settings. Default iOS signing settings request no entitlement.
The normal iPhone 14 Pro simulator login UI was launched and visually checked
with the CarPlay scene registration present. Seventeen iOS fixture checks and
65 shared-player checks passed. These results establish implementation and
phone compatibility, not entitlement approval or in-car readiness.

## Station cover thumbnails

The station list displays each station's Pandora-supplied cover URL, matching
its Mac thumbnail rather than substituting the currently playing album for every
station. Covers load asynchronously into existing CarPlay rows. The shared
Mercury silhouette appears while loading or when no cover is available.
Requests are deduplicated by URL, limited to four concurrent downloads, and
cached in memory. Images are downsampled and resized to fit inside a fixed
256-pixel transparent square canvas. The full image and its aspect ratio are
preserved, with transparent padding where needed. This keeps landscape and
portrait covers at the same full-height row size as square artwork without
cropping or stretching. Sorting, station-art URL
changes, sign-out/account changes, hidden rows, and disconnects cannot apply a
late cover to the wrong row. Refresh retries failed covers. No artwork is stored
in song history or uploaded to iCloud.

## Station sorting

The station list's Sort button pushes a native `CPListTemplate` containing all five
sort modes. Unlike the previous action-sheet popup, this list supports scrolling
on smaller vehicle displays. The active mode is marked Selected. Choosing a mode
applies it and returns to Stations; the standard Back button cancels. Navigation
is serialized, and account-revision checks reject stale selections.


## Cold-launch navigation

Three iPhone reports from 2026-11-10 show SIGABRT in
CPInterfaceController._handleCompletion:withSuccess:error:. Apple documents that
failed template operations without a completion handler raise exceptions. The
old cold-start code called pop-to-root while the initial root presentation could
still be pending, including the signed-out startup path.

The scene now seeds the station list before installing the root and waits for
its successful completion before permitting navigation. Every template operation
has a completion handler; transitions are serialized and rejected operations are
logged without an automatic retry loop. Connection/operation tickets ignore
late replies after disconnect or reconnection. An already-rooted signed-out
scene does not request a redundant pop. Physical-car cold-launch validation is
still required; fixture checks cannot create a real CPInterfaceController.

## Now Playing information

CarPlay shows standard title, artist, album, and artwork metadata with the two
rating buttons. There is no separate information button. Full song details,
lyrics, and artist biographies are available from the circled information button
on iPhone/iPad or Song Info on Mac. Apple's CarPlay Developer Guide prohibits
song lyrics on the CarPlay screen.
