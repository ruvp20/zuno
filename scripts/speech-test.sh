#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p .build
swiftc -enable-bare-slash-regex -D ION_APP -target "$(uname -m)-apple-macos26.0" -module-cache-path .build/module-cache \
    Sources/{SpokenNames,Voice,CloverWake,Whisper,MicrophoneCapture,Intelligence,ProviderProfile,AION,Planner,CommandCore,Platform}.swift Tests/Speech.swift -o .build/speech-test
for name in Zuno Ion; do
    say -v Samantha -o ".build/wake-$name.aiff" "[[slnc 750]] Hey $name, open GitHub and then open Notes. [[slnc 1800]]"
    .build/speech-test ".build/wake-$name.aiff"
done

say -v Samantha -o .build/wake-paused.aiff '[[slnc 750]] Hey Zuno. [[slnc 1400]] Open Notes. [[slnc 1800]]'
.build/speech-test .build/wake-paused.aiff --notes-only

for voice in Samantha Rishi Daniel; do
    say -v "$voice" -o ".build/bare-$voice.aiff" '[[slnc 750]] Zuno, open Notes. [[slnc 1800]]'
    .build/speech-test ".build/bare-$voice.aiff" --notes-only
done

say -v Samantha -o .build/bare-paused.aiff '[[slnc 750]] Zuno. [[slnc 1800]] Open Notes. [[slnc 1800]]'
.build/speech-test .build/bare-paused.aiff --notes-only

say -v Rishi -o .build/wake-app-names.aiff '[[slnc 750]] Hey Zuno, open Chrome and then open Geet Hub Desktop. [[slnc 1800]]'
.build/speech-test .build/wake-app-names.aiff --chrome-github

# Replay mono 16 kHz samples at capture speed for the two short wake requests.
say -v Samantha -o .build/time-source.aiff '[[slnc 600]] Hey Zuno, what time is it? [[slnc 2300]]'
say -v Rishi -o .build/github-source.aiff '[[slnc 600]] Zuno, open GitHub. [[slnc 2300]]'
for phrase in time github; do
    afconvert -f WAVE -d LEI16@16000 -c 1 ".build/$phrase-source.aiff" ".build/$phrase-16k.wav"
done
.build/speech-test .build/time-16k.wav --clock
.build/speech-test .build/github-16k.wav --github
say -v Rishi -o .build/spotify-source.aiff '[[slnc 600]] Hey Zuno, open Chrome and [[slnc 1000]] go to Spotify and play Karan Aujla. [[slnc 2500]]'
afconvert -f WAVE -d LEI16@16000 -c 1 .build/spotify-source.aiff .build/spotify-16k.wav
.build/speech-test .build/spotify-16k.wav --spotify

# Wait for the cue before speaking. The first feedback must precede the question.
for variant in hey bare; do
    phrase='Hey Zuno'; speaker=Samantha
    if [[ "$variant" == bare ]]; then phrase=Zuno; speaker=Rishi; fi
    say -v "$speaker" -o ".build/solo-$variant.aiff" "[[slnc 600]] $phrase. [[slnc 2000]] What time is it? [[slnc 2000]]"
    afconvert -f WAVE -d LEI16@16000 -c 1 ".build/solo-$variant.aiff" ".build/solo-$variant.wav"
    .build/speech-test ".build/solo-$variant.wav" --before-question --clock
done

# A second address can become the start of a new, final speech segment.
say -v Rishi -o .build/repeated-source.aiff '[[slnc 600]] Hey Zuno. [[slnc 1200]] Zuno, open Chrome, go to Spotify and play Karan Aujla. [[slnc 2400]]'
afconvert -f WAVE -d LEI16@16000 -c 1 .build/repeated-source.aiff .build/repeated.wav
.build/speech-test .build/repeated.wav --spotify

# Mix a steady, changing chord under speech so the endpoint never sees silence.
for command in pause resume skip; do
    phrase="Hey Zuno, $command Spotify."
    if [[ "$command" == skip ]]; then phrase='Hey Zuno, skip this song.'; fi
    say -v Samantha -o .build/control.aiff "[[slnc 600]] $phrase [[slnc 2300]]"
    afconvert -f WAVE -d LEI16@16000 -c 1 .build/control.aiff .build/control.wav
    python3 - <<'PY'
import array, math, wave
with wave.open('.build/control.wav', 'rb') as source:
    samples = array.array('h', source.readframes(source.getnframes()))
    params = source.getparams()
for i, value in enumerate(samples):
    t = i / 16000
    note = (220, 196, 247, 165)[int(t * 2) % 4]
    chord = sum(math.sin(2 * math.pi * t * note * ratio) for ratio in (1, 1.25, 1.5))
    samples[i] = max(-32768, min(32767, round(value + 280 * chord)))
with wave.open('.build/control-mix.wav', 'wb') as output:
    output.setparams(params)
    output.writeframes(samples.tobytes())
PY
    .build/speech-test .build/control-mix.wav "--$command"
done
