# About this fork

This is a personal, AI-maintained fork of [frankea/Whisky](https://github.com/frankea/Whisky), the active community continuation of the archived [Whisky-App/Whisky](https://github.com/Whisky-App/Whisky). The goal is to run as many Windows games as possible on Apple Silicon with free, open-source tooling.

It tracks frankea's `main` and carries only a small set of personal changes on top:

- **Sparkle auto-update checks off** (`SUEnableAutomaticChecks` is false in `Whisky/Info.plist`). frankea's update feed would replace this build with theirs. Update by syncing with frankea and rebuilding (see `AGENTS.md`). Don't use "Check for Updates".
- **Telemetry off** (`PostHogProjectToken` is empty in `Whisky/Info.plist`, which disables PostHog entirely, even if the consent prompt is accepted).
- **`scripts/build-local.sh`** builds an ad-hoc signed Release with hardened runtime off and installs it to `/Applications/Whisky.app`.
- **Force Game Mode** (bottle Config → Performance, off by default). macOS never turns Game Mode on for Wine games by itself, so this forces it on with Apple's `gamepolicyctl` (needs Xcode) while the bottle runs, then sets it back to automatic. Logic and watcher in the new `WhiskyKit/Sources/WhiskyKit/Whisky/GameMode.swift` (tests in `GameModeTests.swift`); small upstream edits in `BottlePerformanceConfig.swift`, `BottleSettings.swift` (`gameMode`), `Wine.swift` (launch hook next to Discord's), `Whisky/AppDelegate.swift` (`GameMode.reconcile()` at launch), `Whisky/Views/Bottle/PerformanceConfigSection.swift` (toggle) and three `config.gameMode*` English/en-GB strings in `Whisky/Localizable.xcstrings`. A candidate for a frankea pull request.
- **`AGENTS.md`** and this file.

Everything else (the Wine engine download, Apple Game Porting Toolkit import for D3DMetal/DirectX 12, DXMT/DXVK, launchers, bottle import from the original Whisky) is frankea's work; see `README.md`.

The pre-frankea version of this fork (Wine runtime built from CrossOver source, see its `Runtime/build.sh`) is preserved on the `archive/pre-frankea` branch.

## Known issues

- **App shortcuts ignore a program's saved Arguments** (frankea bug): shortcuts run `WhiskyCmd run <bottle> <exe>`, and the CLI passes only the arguments on its own command line (`Program.launch(args:)`), while the app uses `settings.arguments`. Workaround: append `-- <args>` to the `exec` line in the shortcut's `Contents/MacOS/launch` (done for `~/Applications/Deadly Days.app`, `-- -dx12`; regenerating the shortcut drops it).
- **Repack installers stuck at "Unpacking…"** (FreeArc-based Inno Setup installers): an engine bug on macOS, not fixed in Whisky's current engine. See "FreeArc installers" in `AGENTS.md` for the cause and a working workaround.

## Open items (not started; the user decides)

- Offer **Force Game Mode** and a fix for **shortcuts ignoring saved Arguments** to frankea as pull requests (would shrink this fork's delta).
- File the macOS FreeArc/large-address-aware memory bug upstream on `frankea/winecx-gptk` (public issue under the user's GitHub account; keep it to the technical bug and WineHQ bug 59472's test case, no mention of games or repacks).
- Add **automatic `-dx12` for Unreal Engine 5 games** when Recommended picks D3DMetal (see "Unreal Engine 5" in `AGENTS.md`); also a frankea pull request candidate.
- Optionally build our own Wine engine from `dappermint/winecx` + the `winecx-gptk` recipe instead of downloading frankea's (a few hours of work plus 15–30 min per rebuild); not started.

## Set up on this Mac, outside git

- **Engine:** WhiskyWine 4.8.11 (Wine 11.19), updated through the in-app prompt; D3DMetal 3.0 redeployed into it automatically. Sparkle being off only covers the app: engine update prompts still appear. Read frankea's release notes, then accept.
- **Deadly Days: Roadtrip** (bottle "Deadly Days - Roadtrip", UE 5.8, installed with the FreeArc workaround): Recommended backend, program Arguments `-dx12`, Force Game Mode on, VC++ 14.52 runtimes from Microsoft, DualShock 4 fix (`WineBus\Devices\054c` `Hidraw`=0). The game's own settings are in true fullscreen, 60 FPS cap. Launch it from the Whisky bottle page or `~/Applications/Deadly Days.app` (hand-edited with `-- -dx12`; lost if recreated).
- **Steam bottle** (imported from the original Whisky): Recommended backend, so Steam's UI gets DXVK.

## Using it

1. Run `scripts/build-local.sh` (Xcode 26+, SwiftLint).
2. Open Whisky. First run installs Rosetta if needed and downloads the Wine engine (~480 MB).
3. Bottles from the original Whisky (`~/Library/Containers/com.isaacmarovitz.Whisky`) can be imported; see the app's bottle import.
4. DirectX 12: import Apple's D3DMetal under **Settings → Game Porting Toolkit → Import from Game Porting Toolkit…**. Either Apple's official disk image (developer.apple.com/games/game-porting-toolkit, needs an Apple Account sign-in, newest version) or the `Game Porting Toolkit.app` extracted from [Gcenx's release](https://github.com/Gcenx/game-porting-toolkit/releases) works; the importer checks Apple's signatures either way. This Mac currently has D3DMetal 3.0 from Gcenx's 3.0-3 release (SHA-256 `d377683937340f914823dbb2e1252b329cbf834ff58907d0293db8cebf0e392e`). D3DMetal is Apple's closed-source software, licensed for use on your own Mac only, so it's imported locally and never stored in this repository.
