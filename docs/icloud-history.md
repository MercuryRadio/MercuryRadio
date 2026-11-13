# Optional iCloud song-history sync

## User behavior

Sync is **off by default on each device**. The preference is a local UserDefaults
value, never an iCloud preference. Turning it on on one device cannot opt in
another device. Mac: Settings → General → Song History. iPhone: player gear menu
→ Settings → Song History. Enable it on both devices, using the same Apple and
Pandora accounts.

Local history loads immediately and remains the playback source of truth.
Opting in merges existing local and iCloud history; it also uploads existing
local entries. Requests are coalesced on login and local history changes, run
when the app becomes active, and retry every five minutes while the process is
running. Sync Now provides a manual retry. iOS background suspension may delay
sync until the app is active. No background task or push entitlement is needed.

Turning it off cancels pending work and ignores late results. Requests already
sent may finish on Apple's servers. Local history and previously uploaded iCloud
history remain intact; this toggle is not a cloud-data deletion command.
Signing out invalidates pending results and prevents cross-account imports.
Cloud failures appear in settings and never block playback or local history.

## Storage and merging

- One shared container: `iCloud.app.mercuryradio.MercuryRadio`.
- Uses only the user's **private** CloudKit database.
- A custom zone per SHA-256-hashed Pandora account identifier.
- `HistoryEntry` records, named by playback-occurrence UUID, with one `payload`
  Bytes field containing the same metadata as the local history archive.
- No passwords, user authentication tokens, stream URLs, resume queues, or audio
  are uploaded. History metadata includes song/feedback identifiers used for
  Pandora feedback, artwork URLs, the station, and playback time.
- Repeated actual plays have different UUIDs and remain separate. The same
  occurrence imported repeatedly is deduplicated. The newest 500 occurrences
  are retained, ordered by playback time and UUID for deterministic ties.
- Feedback updates carry an optional `updatedAt` timestamp. Old local archives
  decode without it and use their playback date as the initial version. The
  newest update wins; ties use the rating's numeric value deterministically.
  This assumes reasonably accurate device clocks.
- Cloud updates use optimistic record versions. Concurrent edits fail rather
  than overwrite unseen data, then fetch/merge again on the next sync attempt.
- Results merge against the latest local history so in-flight local changes
  survive. The active Pandora account and sync generation must still match.
- Cloud reads paginate through zone changes from the beginning each time and
  prune old records; no query indexes or persisted change-token cache are used.

This syncs history metadata. It does not replay songs, sync playback position,
or discover songs played through Pandora's own apps. Pandora still owns the
actual thumbs feedback; a history import does not send new feedback requests.

## Apple developer setup (required)

The source includes CloudKit entitlements for Mac and iOS. Apple developer
resources and signing profiles must also authorize the container:

1. In Xcode, select MercuryRadio → Signing & Capabilities for your team. Enable
   iCloud with CloudKit and create/select
   `iCloud.app.mercuryradio.MercuryRadio`. Associate the app identifier with that
   same container for both Mac and iOS. Let Xcode regenerate compatible profiles.
2. Keep the Mac sandbox/network entitlements. iOS builds now use
   `AppleApp/CarPlay.entitlements` after CarPlay approval; it includes the same
   CloudKit entries. `AppleApp/Cloud.entitlements` is retained as a cloud-only
   alternative if needed.
3. Sign into iCloud on both test devices. In Development, the first successful
   sync creates the `HistoryEntry` record type and Bytes `payload` field.
4. Before distribution, deploy that schema to Production in CloudKit Console.
   Private user data is not copied from Development to Production.

No container, provisioning profile, or production schema is created by the
source change or the automated tests. Without this setup, opt-in sync cannot be
validated against Apple's service. Builds without provisioning must leave the
option off; existing local behavior remains available.

Apple references:
- https://developer.apple.com/documentation/cloudkit/enabling-cloudkit-in-your-app
- https://developer.apple.com/icloud/cloudkit/designing/

## Validation

`scripts/check-player.sh` injects a fake cloud service and checks opt-out,
import/persistence, deduplication, feedback versioning, repeated plays, the
500-entry limit, offline failure, cancellation, and account isolation. It never
contacts iCloud. `scripts/check-radio-service.sh` covers playback and history.

Two-device release check (requires the developer setup above):

1. With sync off on both devices, play different songs and confirm independent
   local histories survive relaunch.
2. Enable on Mac only. Confirm iPhone remains off and its history does not change.
3. Enable on iPhone and tap Sync Now on both. Confirm the combined history with
   no duplicate occurrence; a deliberately repeated song should appear twice.
4. Rate a history entry, sync both, and confirm the newer rating appears. Repeat
   with a delayed/offline device, then reconnect and sync again.
5. Disable during a request and sign out during a request. Confirm late replies
   cannot modify the disabled device or a newly signed-in Pandora account.
6. Disconnect the network or sign out of iCloud. Confirm playback and local
   history still work and settings report that syncing is unavailable.

Live iCloud and these two-device checks have not been performed in this session.
