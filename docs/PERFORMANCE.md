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
