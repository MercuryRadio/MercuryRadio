# Optional iCloud listening-activity sync

## User behavior

The public checkout uses local history. [Enable CloudKit at build time](release-1.3.0.md#optional-capabilities) to expose the sync controls. Sync is **off by default on each device**. The preference is a local UserDefaults
value, never an iCloud preference. Turning it on on one device cannot opt in
another device. Mac: Settings → General → Listening Activity. iPhone: player gear menu
→ Settings → Listening Activity. Enable it on both devices, using the same Apple and
Pandora accounts.

Local history loads immediately. Audio queues and playback positions stay local.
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
2. Keep the Mac sandbox/network entitlements. Provisioned iOS builds can use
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

## Last-station restoration

The same per-device opt-in also exchanges the selected station token, an activity
timestamp, a tie-breaking change UUID, and explicit playing/paused intent. The
existing `syncSongHistoryWithICloud` preference key is preserved. A locally cached
selection is stored under a hashed Pandora account key; existing history-only
builds need updating on both devices to publish this additional state.

A separate private `LastStation-<account hash>` zone contains one `selection`
record. It reuses the already deployed `HistoryEntry` type and Bytes `payload`
field, with a station-selection payload in this distinct zone. Older clients'
history pruning cannot touch it, and no new CloudKit schema fields are required.
Newest activity timestamp wins, with change UUID breaking ties deterministically.
Optimistic versions prevent a concurrent write from overwriting an unseen update.
Device clocks should be accurate. Recording a station choice, starting playback,
or explicitly pausing updates the selection; background checkpoints and shutdown
pauses do not falsely claim a newer choice. Sync is still subject to iOS background
suspension and network availability; force-quitting cannot guarantee an upload.

At sign-in, autoplay-enabled clients wait for the station exchange before restoring
playback, with a five-second bound. A different station fetches a fresh playlist;
a matching station can use its valid local checkpoint. Cloud paused intent keeps
audio stopped. Missing/deleted stations fall back to the local checkpoint. Disabled
autoplay makes no automatic station selection. Manual playback actions, account
changes, and opt-out invalidate pending startup restoration. Later cloud replies
may update the cached choice but never switch an active player's station.
Station sync failure does not prevent history sync or local playback.

The fake-cloud player checks cover phone A → tablet B → phone restoring B,
fresh playlists, paused state, active playback, manual choices during a request,
slow/offline fallback, invalid station tokens, and metadata-only payloads. Real
Apple CloudKit propagation and physical two-device handoff still need checking.
