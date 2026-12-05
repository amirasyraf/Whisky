# AGENTS.md

Personal fork of [frankea/Whisky](https://github.com/frankea/Whisky) (GPL-3.0), maintained by AI agents for one user. Goal: run as many Windows games as possible on Apple Silicon Macs with free, open-source components only. Never require or bundle CrossOver (paid) binaries. Read `FORK.md` for what this fork changes and why.

## Critical instructions

1. **Always commit and push finished work.** When an implementation is done and verified, commit it to `main` and push to `origin` in the same task. The user has granted standing authorization for this; don't ask again. Never leave verified work uncommitted or unpushed, and never push unverified work. Because `main` is periodically rebased onto frankea (see "Syncing with frankea"), pushing `main` after a sync needs `git push --force-with-lease origin main`; that is authorized for `main` only, and only right after a verified sync. Otherwise never force-push or rewrite remotes, and report push failures instead of working around them.
2. **Documentation is living and must always be current.** Every change updates the affected docs in the same commit: this `AGENTS.md`, `FORK.md` and code comments. That includes new pitfalls, changed versions, new workflows and anything you learned that the next agent needs. Remove or correct stale statements when you notice them, even when they're unrelated to your current change. A change with outdated docs is not done.
3. **Keep the fork's delta small.** Every line we change in frankea's files is a future merge conflict. Prefer new files (like `FORK.md`, `scripts/build-local.sh`) over edits to upstream files, keep necessary upstream edits minimal and listed in `FORK.md`, and keep our changes as a few clean commits on top of frankea's `main`. Fixes that would benefit everyone belong upstream: propose a frankea pull request to the user instead of carrying them here.

## Remotes and branches

- `origin`: the user's fork, `git@github.com:amirasyraf/Whisky.git`. `main` is frankea's `main` plus our commits on top.
- `frankea`: `git@github.com:frankea/Whisky.git`, the upstream we track.
- `upstream`: the archived original `Whisky-App/Whisky`, for history only.
- `archive/pre-frankea` (on `origin`): the fork before it moved onto frankea, including the self-built CrossOver-source Wine runtime (`Runtime/build.sh`). Don't delete it.

## Syncing with frankea

1. `git fetch frankea` and review what changed (`git log --oneline main..frankea/main`, plus `CHANGELOG.md`).
2. `git rebase frankea/main`, resolving conflicts in favour of frankea's code except for the deliberate changes listed in `FORK.md`.
3. Verify (below), update `FORK.md`/`AGENTS.md` if anything moved, then `git push --force-with-lease origin main`.

## Project layout (frankea's)

- `Whisky/`: SwiftUI app. `WhiskyKit/`: core Swift package (bottles, Wine process and environment, engine download in `WhiskyWine/`, Game Porting Toolkit import in `WhiskyWine/GPTKImporter*.swift`). `WhiskyCmd/`: `whisky` CLI. `WhiskyThumbnail/`, `WhiskyUITests/`.
- The Wine engine is a prebuilt `Libraries.tar.gz` downloaded on first run and verified by SHA-256 from frankea's version feed (`WhiskyKit/Sources/WhiskyKit/Utils/DistributionConfig.swift`). Engines are built by [dappermint/winecx-gptk](https://github.com/dappermint/winecx-gptk): Wine with CrossOver's Mac changes, DXVK, DXMT and the hooks D3DMetal needs.
- The bundle ID is `com.franke.Whisky`: the engine lives in `~/Library/Application Support/com.franke.Whisky/Libraries`, bottles in `~/Library/Containers/com.franke.Whisky/Bottles`. Bottles from the original Whisky (`com.isaacmarovitz.Whisky`) can be imported (`LegacyBottleImport.swift`).
- frankea's own docs are in `docs/` and `CONTRIBUTING.md`. Read them before changing an area.

## Build and verify

- Prerequisites: Xcode 26+, Rosetta 2, SwiftLint (the build fails without it), SwiftFormat for `swiftformat --lint .` (CONTRIBUTING pins 0.58.7; note any version mismatch).
- `scripts/build-local.sh` builds and installs `/Applications/Whisky.app` (`--no-install` to only build). There is no Apple signing identity on this Mac, so builds are ad-hoc signed with hardened runtime off.
- Before pushing code changes: `swiftlint lint --strict`, `swift test --package-path WhiskyKit`, `scripts/build-local.sh`, then launch the app and check `~/Library/Logs/DiagnosticReports/Whisky-*.ips` for new crashes. For behaviour changes, exercise the feature (screenshots work: Ghostty has Screen Recording permission).
- D3DMetal check without a game: cross-compile a small program with Homebrew's `x86_64-w64-mingw32-g++` (outside the repo) that creates a window, a DXGI factory, and D3D11 and D3D12 devices and prints the results. Get the exact launch command with `WhiskyCmd run <bottle> <exe> --command` (the CLI is `/Applications/Whisky.app/Contents/Resources/WhiskyCmd`), drop `start /unix` and run it to see the program's stdout (`--follow` doesn't show it). Expected with D3DMetal: adapter "AMD Compatibility Mode", D3D12 feature level 12_2. The import can be scripted with a throwaway SwiftPM tool calling `GPTKImporter.locatePayload` → `validatePayload` → `importPayload` → `deployStoredPayload` (the same calls as the Settings button).
- Game-level checks: Steam in a bottle (sign-in window must render), then the actual game. Run long jobs (builds, downloads, Wine sessions) in the background.

## Known pitfalls

- **Ad-hoc builds and embedded frameworks:** with hardened runtime on, library validation refuses frameworks signed by another team (Sparkle, PostHog), and the app dies at launch with dyld "different Team IDs". `scripts/build-local.sh` turns hardened runtime off for this reason.
- **Sparkle would replace the fork:** the feed points at frankea's signed releases (same bundle ID). Keep automatic checks off; never use "Check for Updates".
- **Steam quits:** the Steam window belongs to `steamwebhelper.exe`. Cmd+Q is ignored and quitting it from the Dock makes `steam.exe` respawn it. Quit with Steam → Exit or Whisky's File → Kill All Bottles (Cmd+Shift+K).
- **D3DMetal needs a matching Wine.** Apple's D3DMetal patches Wine's internals when it loads, so it only works on Wine builds carrying CrossOver's changes plus fixes like winecx-gptk's. Copying Game Porting Toolkit files into a plain CrossOver-source build crashed in this fork's earlier attempt (`archive/pre-frankea`). Use frankea's engine and importer.
- **Apple's license:** Game Porting Toolkit / D3DMetal may be used on the user's own Mac but not redistributed. Never commit, publish or upload it, or a runtime containing it.
- **Rosetta:** the whole x86 Wine stack depends on Rosetta 2, which Apple is winding down after macOS 27. Track this as a long-term risk.
- **FreeArc installers (`unarc.dll`/`ISDone.dll`, e.g. Inno Setup repacks with `*.bin` archives) hang at "Unpacking…" with one thread at 100% CPU and the first output file at 0 bytes.** Cause: FreeArc's largest-free-block binary search (`lo=0, hi=0xFFFFFFFF`) overflows if a 2 GB `VirtualAlloc(MEM_RESERVE)` succeeds, then loops forever on 0-byte reservations. Windows refuses that 2 GB block; Wine's new WoW64 grants it at `0x7FFF0000` to large-address-aware 32-bit programs (Inno's `setup.tmp` is LAA). Upstream fixed it in Wine 11.16 (WineHQ bugs 58698/59472, commit `f4c5b041`: `reserve_area(0xfff00000, 0xffff0000)` for LAA WoW64). Our engine (winecx 11.19) contains that commit but it is ineffective on macOS: the Mac preloader already reserves `0x1000–0x200000000` as one area, so the extra `reserve_area` doesn't split it (inferred from source; a relay trace showed the 2 GB block still granted at `0x7FFF0000`). A proper fix belongs in the engine (`frankea/winecx-gptk`), not this app. Not helped by `WINEMSYNC=0`/`WINEESYNC=0`; `WINEPRELOADRESERVE` can't help because Wine overwrites it for child processes (`loader.c`), and `WINE_LARGE_ADDRESS_AWARE` can only force LAA on. Workaround, verified on a FitGirl repack (install completed, 52/52 files passed the installer's CRC check): start `setup.exe`, copy the `setup.tmp` it extracts to `%TEMP%\is-*.tmp\`, stop the bottle, clear the LAA bit (`0x20` in the PE file header Characteristics) in the copy, and run the copy directly with the original arguments (`/SL5="$0,<n>,<n>,Z:\…\setup.exe"`, read them from `ps`; replacing the window handle with `$0` worked), optionally with `/SILENT /SUPPRESSMSGBOXES /DIR=C:\Games\<name>`.
- **Unreal Engine "Microsoft Visual C++ 2015-2022 Redistributable (x64) is required" with the runtime already installed:** UE's bootstrap launcher (the small `<Game>.exe` in the install root) reads `Major`/`Minor`/`Bld` from `HKLM\SOFTWARE\Microsoft\VisualStudio\14.0\VC\Runtimes\x64` and compares them with the version the game was built against; Wine's builtin `msvcp140*.dll` don't count. Older bundled redists (e.g. 14.44) fail this check for recent builds. Install Microsoft's current x64 and x86 redists (`https://aka.ms/vc14/vc_redist.x64.exe`, `…x86.exe`; check that the SHA-256 matches the one embedded in the final `download.visualstudio.microsoft.com` URL) with `/install /quiet /norestart`. Fixed Deadly Days: Roadtrip (needed > 14.44; 14.52 works).
- **PlayStation controllers (DualShock 4, DualSense) don't work in XInput-only games:** winebus prefers hidraw for Sony pads (`is_hidraw_enabled` in `dlls/winebus.sys/main.c`), so SDL skips them (`ignoring non-hidraw device 054c:…` with `WINEDEBUG=+hid`) and no `WINEXINPUT\…&IG_00` device exists for `xinput1_4`. Fix per bottle: `HKLM\System\CurrentControlSet\Services\WineBus\Devices\054c` → `Hidraw` (REG_DWORD) = 0, then restart the bottle. Leave it off in bottles where a game or Steam Input uses the pad natively. Verified with a Bluetooth DualShock 4 (054c:09cc).
- Kernel-level anti-cheat games won't run under any Wine; don't spend effort there.
- Never use the `question` tool in this environment; ask the user in plain text.
