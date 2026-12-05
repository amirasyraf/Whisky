# About this fork

This is a personal, AI-maintained fork of [frankea/Whisky](https://github.com/frankea/Whisky), the active community continuation of the archived [Whisky-App/Whisky](https://github.com/Whisky-App/Whisky). The goal is to run as many Windows games as possible on Apple Silicon with free, open-source tooling.

It tracks frankea's `main` and carries only a small set of personal changes on top:

- **Sparkle auto-update checks off** (`SUEnableAutomaticChecks` is false in `Whisky/Info.plist`). frankea's update feed would replace this build with theirs. Update by syncing with frankea and rebuilding (see `AGENTS.md`). Don't use "Check for Updates".
- **Telemetry off** (`PostHogProjectToken` is empty in `Whisky/Info.plist`, which disables PostHog entirely, even if the consent prompt is accepted).
- **`scripts/build-local.sh`** builds an ad-hoc signed Release with hardened runtime off and installs it to `/Applications/Whisky.app`.
- **`AGENTS.md`** and this file.

Everything else (the Wine engine download, Apple Game Porting Toolkit import for D3DMetal/DirectX 12, DXMT/DXVK, launchers, bottle import from the original Whisky) is frankea's work; see `README.md`.

The pre-frankea version of this fork (Wine runtime built from CrossOver source, see its `Runtime/build.sh`) is preserved on the `archive/pre-frankea` branch.

## Known issues

- **Repack installers stuck at "Unpacking…"** (FreeArc-based Inno Setup installers): an engine bug on macOS, not fixed in Whisky's current engine. See "FreeArc installers" in `AGENTS.md` for the cause and a working workaround.

## Using it

1. Run `scripts/build-local.sh` (Xcode 26+, SwiftLint).
2. Open Whisky. First run installs Rosetta if needed and downloads the Wine engine (~480 MB).
3. Bottles from the original Whisky (`~/Library/Containers/com.isaacmarovitz.Whisky`) can be imported; see the app's bottle import.
4. DirectX 12: import Apple's D3DMetal under **Settings → Game Porting Toolkit → Import from Game Porting Toolkit…**. Either Apple's official disk image (developer.apple.com/games/game-porting-toolkit, needs an Apple Account sign-in, newest version) or the `Game Porting Toolkit.app` extracted from [Gcenx's release](https://github.com/Gcenx/game-porting-toolkit/releases) works; the importer checks Apple's signatures either way. This Mac currently has D3DMetal 3.0 from Gcenx's 3.0-3 release (SHA-256 `d377683937340f914823dbb2e1252b329cbf834ff58907d0293db8cebf0e392e`). D3DMetal is Apple's closed-source software, licensed for use on your own Mac only, so it's imported locally and never stored in this repository.
