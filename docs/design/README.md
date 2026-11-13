# Mercury Radio — Winged Note

The musical note identifies the app's purpose. Its flag becomes a swept messenger wing, a reference to Mercury, the Roman counterpart of Hermes. The bright silver note and cool blue wing sit on a deep celestial-blue background. This is original artwork, not an SF Symbol or a copy of the Hermes icon.

The silhouette uses two broad foreground shapes, with open space between the three feathers. Its principal identity remains intact in monochrome, dark, clear, and tinted appearances. The geometry is optically centered and leaves room for the system's rounded-square mask. There are no letters, labels, intricate illustrations, or copied interface controls.

## Source and native delivery

- `MercuryRadio/Player/MercuryTheme.swift`: shared vector geometry and the app's placeholder mark.
- `MercuryRadio/AppIcon.icon`: editable Icon Composer document with the winged-note layer, native gradient, and system-drawn shadows/highlights.
- `MercuryRadio/Assets.xcassets/AppIcon.appiconset`: flattened vector exports retained alongside the native icon. The current Xcode build prioritizes the matching `.icon` document.
- `scripts/generate-app-icon.swift`: regenerates the note layer, unmasked Mac/iOS/CarPlay PNG assets, and border-free in-app logo from the shared geometry.
- `scripts/render-app-icon.sh`: exports native material previews using Icon Composer, then regenerates bundled PNG assets directly from the vector artwork. Preview exports are not used as bundled icons because they include a rendered perimeter.
- `scripts/icon-contact-sheet.swift`: assembles the review sheet without altering the icon artwork.

App-icon source canvases are square and unmasked, with no baked outer border or perimeter highlight. The silver shading belongs to the note itself. The iOS catalog includes a 1024-pixel icon and explicit 120/180-pixel CarPlay renditions. The in-app branding image has rounded corners but no rim. Icon Composer and macOS supply masking, refraction, specular highlights, and appearance adaptation. Dark mode uses an explicit system-light fill for the note so the automatic treatment does not lose its stem against the dark background.

## Visual review

![Native appearance and size review](mercury-icon-review.png)

The sheet contains actual exports for Default, Dark, Clear Light, Clear Dark, Tinted Light, and Tinted Dark, plus 16-, 32-, and 64-pixel images shown at actual size. Tinted previews demonstrate the renderer's chosen example tint; the real app icon follows the user's system choice. Clear backgrounds respond to their surroundings; the review sheet displays them over neutral backgrounds.

The build must successfully compile `AppIcon.icon`, emit `AppIcon.icns` and `Assets.car`, and use the MercuryRadio application identifier. Rendered previews and a build are validation, not an Apple certification of the artwork.

## Apple guidance reviewed

- [App icons](https://developer.apple.com/design/human-interface-guidelines/app-icons): simple centered composition, flat unmasked layers, consistency across appearances, and system-owned effects.
- [Icon Composer](https://developer.apple.com/icon-composer/): native layered delivery and appearance annotation.
- [Say hello to the new look of app icons — WWDC25](https://developer.apple.com/videos/play/wwdc2025/220/): simplified frontal artwork, bold shapes, breathing room, and restrained backgrounds.
- [Create icons with Icon Composer — WWDC25](https://developer.apple.com/videos/play/wwdc2025/361/): SVG layer workflow, native materials, appearance review, and Xcode delivery.
- [Icons](https://developer.apple.com/design/human-interface-guidelines/icons): recognizable shapes and vector consistency.
- [Creating your app icon using Icon Composer](https://developer.apple.com/documentation/xcode/creating-your-app-icon-using-icon-composer): layer organization, fill variants, and project integration.
