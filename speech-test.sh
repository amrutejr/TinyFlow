#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
engine=.build/tinyasr
if [[ ! -f .build/speech.tzf || ! -f .build/vad.onnx || ! -f .build/tinypar.tpar || ! -f "$engine/target/release/libtinyasr.a" ]]; then
    ./test.sh
fi
swiftc -parse-as-library -import-objc-header "$engine/include/tinyasr.h" Tests/SpeechExamples.swift \
    Sources/{Intelligence,SpokenCorrections,SpokenFormat,Library,Engine}.swift \
    "$engine/target/release/libtinyasr.a" -o .build/examples
i=0
while IFS= read -r phrase; do
    i=$((i+1))
    say -v Samantha -o ".build/example$i.aiff" "$phrase"
    afconvert -f WAVE -d LEI16@16000 -c 1 ".build/example$i.aiff" ".build/example$i.wav"
done <<'SAMPLES'
Let's meet at four. No, actually, make it six.
Send the invoice on Tuesday. Sorry, I mean Thursday, at five p.m.
Order twelve boxes. No, wait, make that fifteen.
I'm using Whisper Flow and Tiny Flow, with Tiny A S R and Groq.
Bullet point call Sam, next bullet book tickets, next bullet send the report.
Please send three tickets to Sam, actually make that five tickets to Sam.
Let's meet at four. No actually, make it six. No wait, seven.
Hey Zoe, um, can you, can you please share the link? Thanks.
SAMPLES
.build/examples
