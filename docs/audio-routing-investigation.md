# Discord output investigation

On October 26, 2026, Discord voice and embedded media were reported to become
inaudible when Mercury paused or quit. Discord continued to show active playback,
and opening its Voice & Video settings restored sound. Reports involved AirPods
and other wireless headphones; screenshots showed Arctis Nova Pro Wireless with
Discord input/output set to macOS Default. This is a reported symptom, not yet a
reproduced or diagnosed defect.

Mercury's Mac adapter uses AVPlayer. Ordinary Pause calls `player.pause()`;
it does not deactivate an AVAudioSession, set the default device, adjust device
volume, mute another process, or open microphone input. The iOS/tvOS session
activation code does not run on Mac. Termination now explicitly releases Mercury's
item, observers, and media controls. Those cleanup changes do not establish a
fix for the reported Pause symptom.

## Capture a reproduction

With the affected headset connected, start this from the project folder:

```sh
scripts/diagnose-audio.sh 120 > /tmp/mercury-audio-routing.jsonl
```

Compilation may take a few seconds. Wait for “Audio routing capture started” before reproducing. With media playing in Discord, play then pause
Mercury. Leave the silence present for about five seconds, then open Discord's
Voice & Video settings. Note the approximate times of Pause and recovery.
Repeat for quitting in a separate capture if necessary.

The capture stops after two minutes; durations of 1–600 seconds are accepted.
It emits a timestamped JSON object initially and whenever routing metadata
changes. It reads default input/output IDs, device names, sample rates, device
running/alive state, exclusive owner PID, and available output volume/mute
properties. For Mercury and Discord processes it reads PIDs and running/input/
output device assignments. It does not record audio, song information, Discord
messages, credentials, or device addresses, and makes no audio setting changes.
Review device names before sharing. Terminal may need to run outside a restricted
sandbox for macOS audio-service access. No sudo or microphone permission is needed.

Compare device IDs, sample rates, volume/mute, and Discord output assignment
before Pause, during silence, and after recovery. Unchanged metadata does not
prove samples remain audible: Discord's playback indicator and an AVPlayer
clock can advance while output is silent. Do not claim a root cause from a
single idle snapshot.

## Current evidence and limits

The production adapter's muted two-player probe checks Pause and repeated
Shutdown while an independent AVPlayer continues advancing. It checks that
readable default device, volume, and mute properties stay unchanged. It exercises
both loopback HTTP and SOCKS proxy paths through `scripts/check-audio-proxy.sh`.
This does not test Discord's output engine or audible Bluetooth playback.

The overnight read-only snapshot found Mercury closed, no running Discord audio
stream, Mac mini Speakers selected, and the affected headset absent. There was
no active failure to measure. No speculative playback workaround or Discord
setting change was applied.

Validation: the bounded diagnostic completed a two-second capture, producing
parseable routing data without audio input permission. Both HTTP and SOCKS
production-adapter probes passed Pause and Shutdown isolation checks on the
currently selected Mac speakers. These probes do not verify audible headset/Discord playback.

## Captured failure and comparison result

The 08:35–08:36 Pacific capture on October 26 includes a user-confirmed failure:
Mercury began output at 08:35:59 and stopped output at 08:36:16. Discord's output
remained running on the same Arctis device. Default input/output selection,
readable mute/volume, and the 44.1 kHz output rate did not change at Pause.
At 08:36:28, opening Discord audio settings activated its headset input and
changed the output to 16 kHz; the user confirmed sound recovered. Input stopped
at 08:36:35 and the output returned to 44.1 kHz at 08:36:38. This establishes
that the failure is not accompanied by a recorded global volume drop; it does
not identify which app, driver, headset behavior, or OS component caused it.
The capture is preserved locally at `/tmp/mercury-audio-routing-2026-10-26-0836.jsonl`.

A temporary Debug comparison disabled Mercury's remote-command registration
and Now Playing publication while retaining its normal AVPlayer behavior. The
user reported the same failure, and also reproduced it using the original
Hermes app and VLC. This points to a shared macOS/Discord/headset interaction;
it does not establish which component is responsible. The comparison switch
was removed before the initial 1.0 commit. Normal system media controls remain
enabled. No Mercury-specific workaround was added; explicit shutdown cleanup
and the read-only routing diagnostic are retained.
