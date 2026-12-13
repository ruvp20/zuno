# Zuno 2.0.0 measurements

Measured on 12 December 2026 on an Apple M4 MacBook Air with 16 GiB of memory,
macOS 27.2.1 (26B131), arm64. Tests ran in the existing desktop session.
The test did not change power settings or system volume.

## Routing

Run `./scripts/benchmark.sh` for an optimized Swift process with one registry.
Each group has six fixed phrases, one setup pass and 30 timed passes. Time
starts with text normalization and ends after typed planning. It excludes
speech, app execution and networking. The harness checks the route, action and
app target for each input. The paraphrase group uses the already-warm registry.
No language-model weights ship for intent matching. It uses local phrase
prototypes and a synonym dictionary. These are repeated examples, not a
measurement of arbitrary natural language or microphone accuracy.

| Workload | n | Median | p95 | Max | Incorrect |
|---|---:|---:|---:|---:|---:|
| Direct commands, aliases and typos | 180 | 2.91 ms | 4.13 ms | 4.61 ms | 0 |
| Local paraphrases | 180 | 2.72 ms | 3.19 ms | 3.52 ms | 0 |

First direct request took 255.71 ms including registry initialization. The
first paraphrase took 3.05 ms. Across five runs the cold first request varied
from 255.71 to 719.67 ms. The app preloads the registry on a background task.
The 360 timed requests routed locally. No provider transport is invoked by
this harness. Separate mock requests to a loopback server test the transport.
The measured p95 values meet the 10 ms and 100 ms routing targets respectively.

## Idle sampling

Launch from Applications. Compare WebKit PIDs before and after launch, then
run `python3 scripts/idle-benchmark.py ZUNO_PID GPU_PID CONTENT_PID NETWORK_PID`.
The script samples macOS ps CPU and resident memory 30 times at one-second
intervals. Summed RSS can count shared pages more than once. Only the main
process and the helpers seen starting with it are included. There is no
separate Zuno backend. Shared macOS speech services are excluded. Treat these
figures as desktop samples, not isolated energy or system-wide memory tests.

| Wake listener | Process set | Median CPU | p95 CPU | Max CPU | Median RSS | p95 RSS | Peak sampled RSS |
|---|---|---:|---:|---:|---:|---:|---:|
| Dedicated, before 16 kHz change | Main + 3 helpers | 3.30% | 4.80% | 5.10% | 192.98 MiB | 193.19 MiB | 193.19 MiB |
| Continuous, final | Main only | 4.95% | 6.80% | 7.50% | 100.83 MiB | 100.88 MiB | 100.89 MiB |
| Continuous, final | Main + 3 helpers | 4.95% | 6.80% | 7.50% | 190.87 MiB | 191.14 MiB | 191.14 MiB |

The under-1% CPU target and the 150 MB combined memory stretch target were
missed. The separate recordings used different input configurations. They
cannot isolate the cost of changing the speech recognizer. Neither run
includes the settings window. No battery, thermal, extended false wake rate,
human speech-to-dispatch latency, Intel hardware or paid endpoint benchmarks
were obtained.

## Artifact

The locally signed universal application occupied 4,380 KiB on disk. The
archive is 2,327,042 bytes. SHA-256 for Zuno-2.0.0-universal.zip is
`372270ef02a3aa819725b38741ff19cdcefa042d20fca3026e50d72f77b00618`.
The binary was checked against the installed copy. A local signature is for
this Mac. Distribution and notarization were outside this verification.

## Zuno 2.1.0 · 13 December 2026

These measurements use the same M4 MacBook Air and the selected built-in
microphone. The first live test on the pre-tuning build completed both of
the user's spoken clock requests. Detection to submission took 3.640 s and
4.635 s. This includes the time spent saying the rest of the question.

### Speech replay

The three mono 16 kHz files were fed at capture speed. Values are milliseconds
from the start of the file, including about 500 ms of leading silence and the
name. These are single traces of synthetic speech. The cue timestamp measures
the software callback, excluding actual speaker output latency.

| Recording | Previous wake | New first cue | New full wake match | Previous submission | New submission |
|---|---:|---:|---:|---:|---:|
| Hey Zuno, what time is it? | 2209 | 1493 | 2512 | 4075 | 2791 |
| Zuno, open GitHub | 4187 | 1447 | 1447 | 4988 | 3131 |
| Hey Zuno, open Chrome and [1 s pause] go to Spotify and play Karan Aujla | 2119 | 1430 | 1430 | 8080 | 7192 |

A cue may precede full recognition. No action is dispatched from a provisional
hint. Full wake matching on the time fixture was slower, although both the
first cue and command submission were earlier. Eight additional clips test
direct transcription separately from microphone buffering. A mixed-format
experiment that prepended 16 kHz context to the old non-realtime “Hey Ion”
fixture yielded “Hey Dion”. That name is intentionally not a wake phrase.

The routing rebuild added a two-second pause after each name in two more
16 kHz fixtures. First feedback arrived 1494 ms into “Hey Zuno” and 1456 ms
into “Zuno”, approximately 314 and 496 ms after the last audible part of
the name. Both feedback events preceded the question. The full matches
were at 2507 and 1456 ms respectively. The human microphone test had a
1.918 s interval between cue dispatch and full recognition. We do not
record the microphone to measure when the user stopped saying the name.

### Local plans

The 2.1 benchmark returned 180/180 correct direct actions and 180/180 correct
paraphrases. Median / p95 / maximum were 3.52 / 4.59 / 5.78 ms for direct
actions and 3.39 / 4.58 / 7.34 ms for paraphrases. First request 316.86 ms.

### Compact wake listening

The release measured 3.90% median CPU, 4.40% p95 and 4.70% max. Median
RSS was 88.36 MiB, p95 and max 88.44 MiB. This is a fresh launch, with
wake armed and chat and Settings unopened. No new WebKit helper was launched.
The same 30 one-second ps samples on 2.0 measured 4.95% CPU and 190.87 MiB
including three WebKit helpers. CPU remains above the 1% stretch target.
Expanded chat and Settings consume more memory and the GPU helper may linger
after folding. An earlier run overlapping the user's spoken tests was excluded
from idle measurements.

### Installed Spotify check

With Spotify signed in and Accessibility granted, the local plan for
“Zuno, open Chrome, go to Spotify and play Karan Aujla.” completed in
6.03 seconds including browser navigation, artist matching and two
playhead observations. Spotify showed “Ashke” and the artist credit.
The Chrome scripting route alone had returned error 12.

The local universal 2.1 ZIP is 2,385,781 bytes with SHA-256
`bc228048bfcd6e80d5cb5789cdf1af035e4f0887336b38b39a6be51e79cf758b`.

A physical microphone retest on the installed build validated two local
steps in 222 ms after submission. Completion including playback verification
took 5.37 seconds from submission. The user confirmed success. Chrome
independently showed progress from 0:07 to 0:10. A 50 ms gap between cue
and confirmed wake is internal timing, not end-to-end microphone latency.

## Zuno 2.2.0 · 13 December 2026

Local plan benchmarks complete before a browser is launched or a model runs.
The direct suite measured 4.78 ms median, 5.94 ms p95 and 7.41 ms maximum
for 180 warm cases. The first direct plan took 310.77 ms. The second set of
180 paraphrased requests measured 4.46 ms median, 4.83 ms p95 and 9.18 ms
maximum. All targets matched. These figures exclude model inference.

All 17 speech fixtures passed on this Mac. With synthesized backing chords
the first cue was requested at 1431, 1453 and 1453 ms from file start for
pause, resume and skip respectively. Submission occurred at 3211, 3287 and
4351 ms. These are generated clips with a leading pause and include speech
duration. They do not establish a wake success rate across speakers or music
volumes. In the live microphone check, Spotify resumed Ashke and switched
to For A Reason. Local execution and verification took 2.08 and 2.47 seconds.
The YouTube Chrome workflow reached verified Ashke playback in 5.91 seconds.
