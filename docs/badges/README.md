# README badges

Original static neutral crystal-glass artwork for Mercury Radio. The transparent PNGs
are rendered at 3× resolution and displayed at 42 points high in the root README.
White highlights and a subtle silver rim are drawn into each image. The center
is translucent, allowing the page background to show through without adding a
blue or peach tint. Static images do not blur the page behind them. The same artwork works on light and dark backgrounds.

Regenerate from the repository root on macOS with Xcode command-line tools:

```sh
swift -module-cache-path /tmp/mercury-badge-modules scripts/generate-readme-badges.swift
```

Add `--preview` to write a light/dark review sheet to
`/tmp/mercury-badges-preview.png`. Labels and appearance are defined in the script.
No external badge service, React dependency, or GitHub Actions workflow is needed.
