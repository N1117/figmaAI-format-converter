#!/bin/bash
set -eu
cd "$(dirname "$0")"
SDK=/Library/Developer/CommandLineTools/SDKs/MacOSX26.5.sdk
if [ ! -d "$SDK" ]; then SDK=$(xcrun --show-sdk-path); fi
APP=build/fixed/LayerPort.app
mkdir -p "$APP/Contents/"{MacOS,Resources}
swiftc -O -sdk "$SDK" -module-cache-path /tmp/LPswiftcache -target arm64-apple-macosx13.0 src/*.swift -o "$APP/Contents/MacOS/LayerPort"
cp Info.plist "$APP/Contents/"
cp -R plugin resources/* "$APP/Contents/Resources/"
codesign --force --sign - "$APP"
codesign --verify --deep --strict "$APP"
