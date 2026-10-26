# Open-source release audit

Reviewed October 22, 2026, on `codex/hermes-feature-parity`, starting at
`33705ff`. This is a repository hygiene and third-party notice review, not a
legal clearance or a guarantee that every possible secret has been detected.

## Repository and history scan

- Inspected the 127 tracked files present at the start of the audit, plus new
  release notices. Examined all locally available refs (including main, the
  feature branch, the old shared-core branch, remote-tracking refs, and Codex
  checkpoint refs) and reflog-reachable objects.
  The checkout is not shallow; GitHub's advertised heads matched the local
  remote-tracking heads, and no remote tags were advertised.
- Gitleaks 8.30.1 came from its official GitHub release; its archive matched the
  published SHA-256 checksum. It scanned 105 ref-reachable commits; including
  reflogs extended the scan to 106 commits. Reports were fully redacted and
  retained locally outside the repository.
- Additional pattern checks covered 792 historical blobs, looking for email
  addresses, home-directory paths, private-key headers, credential-bearing URLs,
  credential-looking filenames, and JWTs. Binary content is not exhaustively
  decoded by these text checks.
- The current release-file scan produced zero Gitleaks findings. History produced
  four findings, plus one more in reflog-only history. Each was compared with
  upstream Hermes source and matches public Pandora partner-profile credentials
  inherited by earlier Swift/Rust/Python implementations. These are not the
  developer's Pandora login or Last.fm testing credentials, but public availability
  does not grant authorization to use them. No credential values are reproduced
  here, and no findings have been hidden with a blanket allowlist.
- Exact matching of the local Last.fm testing API key and shared secret against
  ref/reflog-reachable blobs found zero matches. The local override was not copied
  into the repository or build. No user Keychain items were read for this audit.
  The same testing credentials were absent from commit messages and the built
  Release app; no private-key headers were found in commit messages.
- No personal login credentials, private signing keys, JWTs, or real authenticated
  URLs were identified by these scans. Credential-URL examples and email-like
  strings were reviewed as test fixtures or image filenames.
- At the audit checkpoint, Git author/committer metadata used the former
  project email address. That metadata is visible to anyone who obtains the
  original history and was left intact by the audit. The independent project
  uses `public+git@mercuryradio.app` for new commits. Historical source folders
  remain in the original history even though removed from the current app.
- Home-directory paths found in tracked REA evidence refer to an upstream Hermes
  author's build paths. These are provenance from the reference artifact, not
  local Mercury account data. They were left intact.
- The five README screenshot images were visually reviewed: they use fictional
  demo songs/stations and show no account credentials or personal desktop UI.
  Current tracked PNG EXIF metadata contains resolution/color/dimension fields;
  no ASCII identity, GPS, artist, or user-comment fields were found. Historical
  image pixels were not all manually reviewed.

No history was rewritten, no credentials were revoked or rotated, and repository
visibility was not changed. Future files, remote refs not present locally, GitHub
issues/PR attachments, Actions artifacts, and unreachable objects outside refs
and reflogs are outside the scan's coverage. Secret scanning is heuristic;
repeat it immediately before publication and review any new findings.

## License and packaging work

- Added the MIT License for Mercury Radio's own code, as selected by the owner:
  root `LICENSE` and byte-identical bundled `MercuryRadio-LICENSE.txt`.
- Preserved the complete upstream Hermes MIT notice.
- Added the complete Sparkle 2.10.0 `LICENSE`, copied without modification from
  the pinned package checkout. This includes the bundled bsdiff, sais-lite,
  Ed25519, and SUSignatureVerifier notices, not just Sparkle's MIT paragraph.
- Added `ThirdPartyNotices.txt` identifying the components and distinguishing
  code licenses from service/content/trademark permissions.
- The macOS synchronized Resources directory includes all notices. Both mobile
  resource build phases explicitly include the same four notice files.
- Added ignore patterns for local Last.fm testing overrides, private signing key
  files, PKCS#12 exports, and provisioning profiles. Ignore rules do not remove
  files already present in history and are not a substitute for scanning.
- The macOS Release build passed. Each of the four notice files in its built app
  exactly matches the repository source. Strict recursive signature verification
  passed. The mobile resource references were checked structurally; this audit
  does not claim mobile device testing or a notarized distribution build.

## Service authorization remains unresolved

The MIT license covers Mercury's own code; third-party code retains its own
notices. It does not license Pandora/Last.fm access, third-party credentials,
recordings, artwork, lyrics, or trademarks.

Pandora's [Services Terms of Use, section 6](https://www.pandora.com/legal/)
restrict unauthorized third-party clients, including free clients. No Pandora
authorization for Mercury was established in this review. Its official
[partner access process](https://developer.pandora.com/docs/overview/partner-access/)
is the route for requesting authorization. Existing Hermes-derived partner
profiles do not establish Mercury's permission. Pandora logo assets were present
at this audit checkpoint; the October 26 independent-identity update removes
all four logo/wordmark asset sets, including unused ones. References to Pandora
use ordinary text. Service artwork and text still retain
their respective rights and are not relicensed under MIT.

Last.fm's [API terms](https://www.last.fm/api/tos) require compliance with
attribution/privacy requirements and commercial-use review. Use Mercury's own
registered identity for a public integration. Selling prebuilt binaries should
be disclosed when asking Last.fm about commercial authorization, including
whether scrobbling-only and love/unlove calls have any special treatment.

Publishing source and selling binaries can be permitted by the software licenses
while still conflicting with service terms. Obtain the appropriate permissions
and legal advice before representing the app as cleared for public distribution.
