# Mercury Radio 1.3.0

This GitHub source edition targets macOS, iOS, iPadOS, tvOS, and visionOS 26 or
later. Build it in Xcode using the [shared scheme](../README.md#build-and-run).
A Pandora account is required for listening. This independent project has no
affiliation with Pandora. The [MIT license](../LICENSE) covers the software.
Pandora service access and content remain subject to Pandora’s terms.

## Listening

- The player keeps the whole album cover visible and draws ambient colors from it.
  A missing cover shows the Mercury mark. Reduce Motion keeps the background still.
- On Mac, switch between Stations and History, open the inline song reader,
  or use the mini-player. The glass song card keeps progress visible.
- On iPhone and iPad, tap the cover to show or hide controls. Use the device
  volume buttons and select an output in the player header.
- On Apple TV and Vision Pro, choose a station beside the player. The player
  shows album details, progress, and ratings. Use the TV remote to pause or resume.

## Optional capabilities

A fresh checkout uses local history. For team-specific signing, create
`versions/Local.xcconfig` beside `app.xcconfig`. Git ignores this file.
Set only the options covered by your provisioning profiles. The following
example assumes CloudKit on Mac and iOS, plus CarPlay audio approval on iOS.

```xcconfig
DEVELOPMENT_TEAM = YOUR_TEAM_ID
MERCURY_MAC_ENTITLEMENTS = MercuryRadio/MercuryRadio.entitlements
MERCURY_IOS_ENTITLEMENTS = AppleApp/CarPlay.entitlements
MERCURY_CLOUD_FLAG = MERCURY_CLOUD
```

For CloudKit without CarPlay, use `AppleApp/Cloud.entitlements` on iOS.
The included files reference the original app's container. If using your own
identifiers, update the bundle ID, the selected entitlement files and
`CloudHistorySync.containerIdentifier` consistently. See the
[CloudKit setup](icloud-history.md) and [CarPlay notes](carplay.md).
Keep the cloud flag unset without matching container access.

## Scope and verification

This edition includes source and offline tests. It includes no signed installer,
App Store submission, update feed, or watchOS companion. TV and Vision Pro
distribution icons remain outstanding. The manual **Apple apps** GitHub Actions
workflow runs regression checks and unsigned Release builds. For vehicle testing,
use the [CarPlay checklist](carplay.md). Live playback, device interruptions,
physical audio routing, and real account sync require separate device testing.
