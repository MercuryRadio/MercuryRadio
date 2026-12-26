# Mac interface renders

The `desktop-*.png` images document the unified Mac redesign. Generate them with:

```sh
bash scripts/check-desktop-layout.sh
```

The harness renders hidden native windows using fictional stations and songs,
in-memory history, placeholder artwork, and a silent audio adapter. Saved-login
loading is explicitly disabled for these fixtures. It does not connect to Pandora
or play audio. Captures include inactive native window controls and the toolbar.

- `desktop-dark.png` and `desktop-light.png`: main window with Stations, ambient color pools extending across the sidebar and title bar, separate playback controls, and one song information card. Placeholder artwork uses the neutral ambient palette.
- `desktop-reading.png` and `desktop-reading-dark.png`: persistent reader opening on Artist, with Lyrics available and playback controls and Stations sidebar retained.
- `desktop-reading-unavailable.png`: the next song has no artist biography or lyrics; the reader stays open.
- `desktop-reading-error.png`: inline loading failure with a retry action.
- `desktop-history.png`: History sidebar and inline song details.
- `desktop-mini.png`: dedicated Mini Player with larger artwork on the left and song information above compact controls on the right, sharing playback state with the main window.
- Both players use title-bar controls for switching windows, song information, and volume; the lower playback area has no volume slider or information button.
- `desktop-toolbar-actions.png` and `desktop-toolbar-volume.png`: isolated collapsed and expanded toolbar fixtures. Volume replaces the neighboring actions within the same footprint; native window chrome is shown in the full-window captures.
- `desktop-sidebar-hidden.png`: the same fixed-size window with its sidebar collapsed.
- `desktop-sign-in.png`: centered account entry in the main window.
- `desktop-settings-general.png`, `desktop-settings-appearance.png`, and `desktop-settings-shortcuts.png`: simplified General settings, relocated appearance controls, and the separate keyboard reference. The General capture includes the native Settings tab bar; the other captures show the individual forms.

These are layout renders, not proof of live playback or complete accessibility.
The harness also samples a synthetic warm cover and compares ambient frames at
0 and 12 seconds in both appearances. Its `ambient-*.png` outputs remain in the
temporary render directory; they verify drifting light and stable fixed-time rendering.
Native glass and table cell snapshots can differ from an active window; review
both appearances and accessibility settings in the running app before release.

The prior `desktop-narrow.png` and `desktop-sidebar-narrow.png` show the earlier resizable layout.

The older `player.png`, `stations.png`, `song-info.png`, `compact-player.png`, and
`compact-song-info.png` are historical renders of the former companion-window
interface and are retained for comparison.
