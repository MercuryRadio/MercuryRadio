# Pandora UI MVP

## Design and scope

Mercury Radio remains a small native Pandora client: one player, one detachable Stations panel, and inline sign-in. Native login, streaming, station selection, feedback, and volume remain the service foundation. Winamp skins, local media, equalizers, and plugins remain outside this MVP.

The player emphasizes artwork, left-aligned track information, then transport. Likes/dislikes remain adjacent to playback but visually secondary. A station shortcut returns to navigation. More holds settings/account actions. Stations has a native selectable list with keyboard navigation, search, sorting, refresh, and meaningful empty states. Destructive account changes are away from transport controls.

The compact controls, scrolling song ticker, two-window docking, group dragging, and inline authentication flow are retained. Both headers and the controls have accessibility names and help. Native red/yellow/green traffic lights sit at the left of each window: close, minimize, and compact/restore. Ellipsis menus sit at the far right. The main header has no visible logo or title; its empty area retains dragging and double-click-to-compact. Reduced Motion stops the ticker.

## System appearance decision

Both windows use a native `NSGlassEffectView`, with content installed using the documented `contentView` API. Settings offers Clear (default) and Regular styles. One saved preference updates both windows immediately and applies to windows created later. There is one material per panel, no background tint, no `appearsActive` override, and no forced Dark Mode. This lets macOS control appearance, accessibility, and the material's response to focus. The former opacity preference is ignored.

**Inactive-window frosting is now accepted system behavior**, explicitly confirmed by the user. This version does not claim that native glass remains optically unchanged when Mercury Radio deactivates. It does not capture the desktop, fake keyboard focus, or use private compositor APIs.

A whole-panel material is a deliberate choice for this floating player/navigation design. Opaque artwork remains above it. Native glass is not stacked on decorative content cards; the primary playback button uses the standard glass-prominent control style.

## Original icon

The Winged Note is an original Mercury Radio vector mark: a silver musical note whose flag is the messenger’s wing. `MercuryArtwork` is the shared geometry for UI artwork, static PNGs, and two flat 1024-pixel SVG layers in `MercuryRadio/AppIcon.icon`. The native document owns its gradient and dynamic material annotations; source SVGs contain no outer mask, baked shadows, bevels, highlights, or text. An explicit system-light fill keeps the note legible in Dark appearance. Xcode compiles the layered document into the app. The app accent includes light/dark variants for legibility.

Regenerate the vector layers and static exports:

```sh
xcrun swiftc -parse-as-library -module-cache-path /tmp/mercury-icon-cache \
  MercuryRadio/Player/MercuryTheme.swift scripts/generate-app-icon.swift -o /tmp/mercury-generate-icon
/tmp/mercury-generate-icon MercuryRadio/Assets.xcassets/AppIcon.appiconset
scripts/render-app-icon.sh
swift -module-cache-path /tmp/mercury-icon-cache scripts/icon-contact-sheet.swift docs/design
```

See [the icon design and review](design/README.md) for the native appearance sheet and Apple references.

## MVP acceptance

- Launch into inline login; only reveal Stations after successful connection.
- Sign-out/session expiry returns to login and hides Stations.
- Native Pandora playback, progress, volume, skip, feedback, and track artwork/details remain available.
- Stations supports search, sorting by name/date, native selection, and refresh.
- Window dragging/snapping, compact/restore, minimize/reopen, and group movement remain intact.
- Glass appearance is managed by macOS. No competing slider or forced focus/appearance state.
- App icon is present at every macOS asset-catalog size.
- Build and fixture checks pass; live authenticated playback still requires the user's account test.

## Verification

Run `scripts/check-pandora.sh`, `scripts/check-stations.sh`, `scripts/check-panel-windows.sh`, and `scripts/check-startup.sh`. The protocol fixtures use no real user credentials. The hidden window checks inspect native material policy and docking geometry. The offline preview from `scripts/preview-ui.sh` uses fictional data and cannot send service requests. Its only purpose is visual/interaction QA; it does not simulate working audio playback.

The product is an MVP, not complete Hermes parity. Station editing/creation, song history, media keys, notifications, and packaging/distribution remain future work.

## Apple guidance reviewed

- [Get to know the new design system (WWDC25)](https://developer.apple.com/videos/play/wwdc2025/356/) — hierarchy, grouping, continuity, and restraint.
- [Adopting Liquid Glass](https://developer.apple.com/documentation/TechnologyOverviews/adopting-liquid-glass) — native controls and system adaptation.
- [Toolbars](https://developer.apple.com/design/human-interface-guidelines/toolbars) — functional groups, recognizable symbols, and secondary actions.
- [Icons](https://developer.apple.com/design/human-interface-guidelines/icons) — simple consistent symbols, accessible names, and vector artwork.
- [Human Interface Guidelines](https://developer.apple.com/design/human-interface-guidelines) — platform conventions and accessibility.
- [Materials](https://developer.apple.com/design/human-interface-guidelines/materials) — distinguish functional glass from content; respect system settings.

## Mercury Radio rename

The app display name, executable, and app bundle now use **Mercury Radio**. The Xcode project, target, scheme, source paths, and internal Swift helpers remain named `MercuryRadio`. The name honors Mercury, the Roman counterpart of Hermes. The original internal bundle ID and Keychain service remain unchanged to retain preferences and saved login access.
