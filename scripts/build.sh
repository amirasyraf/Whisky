#!/bin/sh
# Build an ad-hoc signed Release of Whisky and install it to /Applications.
set -eu

cd "$(dirname "$0")/.."
derived="$HOME/Library/Developer/Xcode/DerivedData/WhiskyFork"

xcodebuild -project Whisky.xcodeproj -scheme Whisky -configuration Release \
  -derivedDataPath "$derived" \
  CODE_SIGN_IDENTITY=- CODE_SIGN_STYLE=Manual DEVELOPMENT_TEAM= \
  build

if [ "${1:-}" != "--no-install" ]; then
  rm -rf /Applications/Whisky.app
  ditto "$derived/Build/Products/Release/Whisky.app" /Applications/Whisky.app
  echo "Installed /Applications/Whisky.app"
fi
