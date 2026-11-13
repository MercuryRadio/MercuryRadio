# Apple versioning

One `MercuryRadio` target now builds the native macOS, iOS/iPadOS, tvOS, and
visionOS app. `versions/app.xcconfig` sets the shared app version to 1.2.0;
`versions/apple.json` records `app` (1.2.0) and the shared Swift service `core`
(0.2.0). `python3 scripts/metadata.py` reports that metadata. The build number
remains 1. The 1.2.0 snapshot is recorded in a local commit and `v1.2.0` tag.
Neither is pushed until explicitly requested; this does not create a GitHub
Release.

The earlier separate iOS/iPadOS and tvOS development targets were version 0.1.0
and used bundle ID suffixes. All destinations now use
`app.mercuryradio.MercuryRadio` and the same marketing version. The Mac bundle
identity, Keychain service names, and on-disk preferences/history remain unchanged.
Existing development installations of the suffixed mobile/TV apps are separate
apps; their containers and credentials are not migrated or deleted.

watchOS remains a planned separate companion target. It is not included in the
current app target or represented as a shipping app version.

Release changes are recorded in [CHANGELOG.md](../CHANGELOG.md).
