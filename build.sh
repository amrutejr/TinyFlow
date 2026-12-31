#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
root="$PWD/.build"
app="${1:-$root/TinyFlow.app}"
engine="$root/tinyasr"
rev=c2e03f26442ab2e4b9e14c3919a85eede2f86d84
mkdir -p "$root" "$app/Contents/MacOS" "$app/Contents/Resources"
res="$app/Contents/Resources"
if [[ ! -d "$engine/.git" ]]; then
    git clone --filter=blob:none --no-checkout --depth 1 https://github.com/dkaraush/tinyasr "$engine"
fi
if ! git -C "$engine" cat-file -e "$rev^{commit}" 2>/dev/null; then
    git -C "$engine" fetch --depth 1 --filter=blob:none origin "$rev"
fi
git -C "$engine" checkout "$rev" -- Cargo.toml src include
MACOSX_DEPLOYMENT_TARGET=14.0 cargo build --manifest-path "$engine/Cargo.toml" --release --features c-api
git -C "$engine" show "$rev:models/en-es-it-pt.tzf.gz" | gzip -dc > "$res/speech.tzf"
git -C "$engine" show "$rev:models/silero_vad.onnx.gz" | gzip -dc > "$res/vad.onnx"
git -C "$engine" show "$rev:models/tinypar.tpar.gz" | gzip -dc > "$res/tinypar.tpar"
cp LICENSE TinyASR-LICENSE "$res/"
mkdir -p "$root/TinyFlow.iconset"
swift Tools/Icon.swift "$root/TinyFlow.iconset"
iconutil -c icns "$root/TinyFlow.iconset" -o "$res/TinyFlow.icns"
cp Info.plist "$app/Contents/"
swiftc -swift-version 5 -target "$(uname -m)-apple-macosx14.0" -O -parse-as-library -import-objc-header "$engine/include/tinyasr.h" Sources/*.swift "$engine/target/release/libtinyasr.a" -o "$app/Contents/MacOS/TinyFlow"
# Reuse a configured local signing identity across developer builds. Never
# silently fall back to ad hoc signing if the requested identity is missing.
identity="${SIGN_IDENTITY:--}"
codesign --force --sign "$identity" "$app"
codesign --verify --strict "$app"
