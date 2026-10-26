# Historical investigation

This records the original bridge experiment. The current direct Pandora implementation is described in [pandora-native-investigation.md](pandora-native-investigation.md); Hermes is no longer required at runtime.

# Hermes investigation and implementation decisions

## Song-history verification with REA (2026-10-21)

Static Hopper analysis through REA rechecked the installed Hermes 1.3.1 binary below (same SHA-256). Its history is an app-local archive, not a server-history import:

- `-[HistoryController loadSavedSongs]` at `0x100023150` reads `history.savestate` through `FileReader`. Evidence `ev_eec98e033ffc8d80d46a064f5e2cdd115d1ac4a52e07167e77ad7ed52d1bfe7e`.
- Its completion block at `0x1000232e9` uses `NSKeyedUnarchiver` and adds previously saved songs when absent from the list. Evidence `ev_b304990a918f548d9a21e49fc7b95a8647f8622976b4fe370d6b762ed92bf37d`.
- `-[HistoryController addSong:]` at `0x10002359b` inserts the new song first, then removes index `0x14` (20) while the count exceeds 20. The asynchronous restore can briefly add entries after that trimming; 20 is the normal insertion-time cap, not a proven invariant at every instant. Evidence `ev_99486373ac2f7668faeaf9d2faef053e47b239aaa1eb8a531d43c9f8d97ef0ad`.
- `-[HistoryController saveSongs]` at `0x1000236ee` archives its songs array to `history.savestate` with `NSKeyedArchiver`. Evidence `ev_711eb5cd258f38f9f2d2a6edca205cbe8d2412f7c4983710e204e80a55451f64`.
- `-[HistoryController likeSelected:]` at `0x100023b23` forwards the selected saved Song to the playback controller's rating method. Saving history locally is separate from submitting feedback to Pandora. Evidence `ev_caf86cd8e87a62b642a4c5db72dd62c4b0cf2d2a5a04de4b42de80a89e8d05e5`.

The public `Sources/Controllers/HistoryController.m` corroborates these observations with `HISTORY_LIMIT 20` and the same archive/load paths. This investigation inspected the history save/restore/add/rating paths; it did not run authenticated Hermes playback or establish whether Pandora's current website exposes a separate recent-track endpoint. Hopper pseudocode is recovered code, not original source, and its public API does not report complete function body ranges.

Target: `/Applications/Hermes-Pandora.app`, bundle `com.alexcrichton.Hermes`, version 1.3.1 (2058). REA resolved the executable to `Contents/MacOS/Hermes`, x86_64 Mach-O, SHA-256 `b1ef8e8b09b82f8fb7ee370b1b147e6c74a532ad4c75991be7026863d7aaf3f8`.

## Shipped binary observations (REA + Hopper)

The initial automatic provider selection found no available provider. After the user confirmed the installed disassemblers, an explicit `hopper` binding worked without changing configuration. Binary Ninja was not required.

- Overview: 1,190 analyzed procedures and 2,393 defined strings. Evidence `ev_6ad78eced03f20bf28c731a1999a28ee01c91127648667f45a980885cd10b53d`.
- `-[PlayCommand performDefaultImplementation]`, `0x100024d20`: decompiled output calls the app delegate's playback controller and then `play`, returning a boolean result. Evidence `ev_eb3c3f92d19edb9d42e855345140f2a341b28a9cb0a378428dcdf8cc608dc2bc`.
- `-[SkipCommand performDefaultImplementation]`, `0x100024eda`: calls the playback controller's `next:`. Evidence `ev_1782edc93574f59e56ac50c54d9889b75ef11a86d44729ced27dd5e5694db3e2`.
- `-[NSApplication playbackPosition]`, `0x10002587e`: accesses the controller's playing object and queries progress. Evidence `ev_699db1b87ff8b0ae5aa4f1a70c43c5f8629c6ba26384589642a3854ce437d350`. Exact recovered variable/register types are decompiler artifacts and were not used as an API contract.
- `-[NSApplication setCurrentStation:]`, `0x100025b40`: invokes `playStation:` and refreshes the stations UI. Evidence `ev_5eaefbd3d6e7a3c3b2dc91a3be0b19e97a11e2f249714dc317b37889a58ce70c`.

The complete returned records are retained in `hermes-rea-evidence.json`. Hopper pseudocode is not original source. Its public API does not expose complete function body ranges, and unresolved Objective-C dispatch is not a complete call graph. These are static observations, not evidence of authenticated playback or current Pandora endpoint availability.

## Package/source observations (ordinary filesystem reads)

The shipped `Contents/Resources/Hermes.sdef` defines play, pause, next song, thumbs up/down, playback volume (0–100), playback state, playback position and duration, song metadata, and stations/current station. Position and duration are read-only. The bundle enables AppleScript and identifies the scripting definition.

`Hermes_Repo/Sources/Integration/AppleScript.m` corroborates command routing, volume conversion, and station selection. The Hermes README documents AppleScript integration and distributed song notifications. No Hermes code, credentials, encryption keys, bundled frameworks, or login protocol was copied into the new player.

## Design decisions (inference)

Use the supported scripting surface for Pandora rather than reimplementing an old private login protocol. Serialize fixed AppleScript commands in an actor, poll only after explicit connection, and stop polling on errors. Local AVPlayer playback works independently. Sandbox Apple-event permission is scoped to Hermes, with a usage description for the system Automation prompt.

Use a native main-window renderer rather than embedding Webamp. Sprite coordinates were checked against the primary [Webamp sprite definitions](https://github.com/captbaritone/webamp/blob/master/packages/webamp/js/skinSprites.ts). This intentionally supports a bounded subset of classic skins: main-player bitmap artwork, not full Winamp plugins or secondary windows.

## Verification / remaining unknowns

- Xcode Debug build succeeded with signing disabled. Compiler macros required execution outside the tool sandbox.
- Archive/bitmap checks passed against generated malformed fixtures and two real skins: base 2.91 and Zelda Amp.
- Native app UI was launched and Zelda Amp imported. Full artwork rendering and skin persistence after restart were verified. A background redraw defect discovered during that check was corrected.
- A generated 30-second silent WAV played through AVPlayer; pause, seek, volume adjustment, queue display, and stop were exercised through the native UI.
- The actual Hermes snapshot AppleScript compiled successfully with `osacompile` against the installed dictionary, without executing the script. Launch Services lookup required running that compiler outside the tool sandbox.
- The development UI smoke test used an unsigned build; signed-app Automation consent and sandbox execution remain unverified.
- Live authenticated Pandora streaming remains unverified; Hermes must be signed in and able to access the service. No credentials were requested or read.
