#!/bin/zsh
# Builds PhotoProbe as a real app, because macOS only grants Photos access to an app bundle.
set -euo pipefail
cd "${0:A:h}"
swift build -c release
app=.build/PhotoProbe.app
mkdir -p "$app/Contents/MacOS"
cp .build/release/PhotoProbe "$app/Contents/MacOS/PhotoProbe"
cp Info.plist "$app/Contents/Info.plist"
mkdir -p "$app/Contents/Resources"
rm -rf "$app/Contents/Resources/"*.bundle
cp -R .build/release/Kit_PhotoReading.bundle "$app/Contents/Resources/"
codesign --force --sign - "$app"
[[ "${1:-}" == "--build-only" ]] || open "$app"
