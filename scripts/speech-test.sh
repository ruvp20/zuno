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
