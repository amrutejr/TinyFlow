#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
./build.sh
engine=.build/tinyasr
res=.build/TinyFlow.app/Contents/Resources
codesign --verify --strict .build/TinyFlow.app
cp "$res/speech.tzf" "$res/vad.onnx" "$res/tinypar.tpar" .build/
say -v Samantha -o .build/sample.aiff "Please send the project notes to Sarah before our meeting tomorrow morning."
afconvert -f WAVE -d LEI16@16000 -c 1 .build/sample.aiff .build/sample.wav
swiftc -parse-as-library -import-objc-header "$engine/include/tinyasr.h" Tests/Check.swift Tests/InsertionTests.swift Tests/LearningTests.swift Sources/Insertion.swift Sources/DictationJoin.swift Sources/Learning.swift Sources/TextTarget.swift Sources/Delivery.swift Tests/IntelligenceTests.swift Sources/Cues.swift Sources/NotchLayout.swift Sources/FnGesture.swift Sources/Library.swift Sources/Intelligence.swift Sources/SpokenFormat.swift Sources/SpokenCorrections.swift Sources/Engine.swift Sources/Cleanup.swift "$engine/target/release/libtinyasr.a" -o .build/check
say -v Samantha -o .build/repair.aiff "Let's meet at four. No, actually, make it six."
afconvert -f WAVE -d LEI16@16000 -c 1 .build/repair.aiff .build/repair.wav
.build/check .build/sample.wav .build/repair.wav
