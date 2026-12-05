#!/bin/sh
# Personal fork: build an ad-hoc signed Release of Whisky and install it to /Applications.
#
# Hardened runtime is turned off because its library validation refuses to load the embedded
# Sparkle and PostHog frameworks, which keep their vendors' signatures, into an ad-hoc signed app
# ("different Team IDs").
set -eu

cd "$(dirname "$0")/.."
derived="$HOME/Library/Developer/Xcode/DerivedData/WhiskyFork"

xcodebuild -project Whisky.xcodeproj -scheme Whisky -configuration Release \
  -derivedDataPath "$derived" \
  CODE_SIGN_IDENTITY=- CODE_SIGN_STYLE=Manual DEVELOPMENT_TEAM= PROVISIONING_PROFILE_SPECIFIER= \
  ENABLE_HARDENED_RUNTIME=NO \
  build

if [ "${1:-}" != "--no-install" ]; then
  osascript -e 'quit app "Whisky"' 2>/dev/null || true
  rm -rf /Applications/Whisky.app
  ditto "$derived/Build/Products/Release/Whisky.app" /Applications/Whisky.app
  echo "Installed /Applications/Whisky.app"
fi
