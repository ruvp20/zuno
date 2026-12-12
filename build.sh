#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
mkdir -p .build dist
stage=$(mktemp -d .build/zuno-native.XXXXXX)
app="$stage/Zuno.app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources" "$stage/Zuno.iconset"
cp Info.plist "$app/Contents/"
cp -R ui licenses "$app/Contents/Resources/"
cp Resources/{Pip.wav,chrome-spotify.js,Zuno.png} docs/PROGRESS.md "$app/Contents/Resources/"
swift scripts/icon.swift "$stage/Zuno.iconset"
iconutil -c icns "$stage/Zuno.iconset" -o "$app/Contents/Resources/Zuno.icns"
compile() {
    swiftc -enable-bare-slash-regex -D ION_APP -module-name Zuno -O -target "$1-apple-macos26.0" Sources/*.swift -o "$stage/$1"
}
compile arm64 &
arm_build=$!
compile x86_64 &
intel_build=$!
status=0
wait "$arm_build" || status=1
wait "$intel_build" || status=1
(( status == 0 )) || exit "$status"
lipo -create "$stage/arm64" "$stage/x86_64" -output "$app/Contents/MacOS/Zuno"
# Keep the same designated requirement for local rebuilds.
local_identity=$(security find-identity -p codesigning | awk '/"Zuno Local Signing"/ && !seen++ {print $2}')
signing_identity=${ZUNO_CODESIGN_IDENTITY:-${local_identity:--}}
if [[ -n "$local_identity" && "$signing_identity" == "$local_identity" ]]; then
    requirement="=designated => identifier \"com.ruvp20.ion\" and certificate leaf = H\"$local_identity\""
    codesign --force --timestamp=none --sign "$signing_identity" --requirements "$requirement" "$app"
else
    codesign --force --sign "$signing_identity" "$app"
fi
codesign --verify --strict --all-architectures "$app"
if [[ -e dist/Zuno.app ]]; then
    mv dist/Zuno.app "$stage/Previous.app"
fi
if ! mv "$app" dist/Zuno.app; then
    if [[ -d "$stage/Previous.app" ]]; then mv "$stage/Previous.app" dist/Zuno.app; fi
    exit 1
fi
rm -rf "$stage"
echo "Built dist/Zuno.app from the native Zuno sources"
