# Apple versioning

The macOS app remains at 1.0.0 (`versions/macos.xcconfig`). `versions/apple.json` records the shared Swift service and the macOS, iOS/iPadOS and tvOS app versions. `python3 scripts/metadata.py` reports them. iPhone and iPad share one iOS target and release.

The shared service is 0.2.0 after the Hermes parity additions (genre browsing, song snoozing, quality selection, subscriber profiles, and refreshed-dislike recommendations). The initial iOS/iPadOS and tvOS targets remain at 0.1.0. Increment only the components that change. The macOS 1.0.0 release candidate and initial mobile versions are unchanged; the parity branch does not create a release tag.

The CLI, its adapter version metadata, and the retired Rust C ABI are available only in Git history. The current product consists of the three native visual app targets and their shared Swift code.
