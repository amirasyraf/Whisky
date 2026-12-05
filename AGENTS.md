# AGENTS.md

Personal fork of [Whisky](https://github.com/Whisky-App/Whisky) (archived upstream, GPL-3.0), maintained by AI agents for one user. Goal: run as many Windows games as possible on Apple Silicon Macs with free, open-source components only. Never require or bundle CrossOver (paid) binaries; CodeWeavers' published CrossOver *source* is fine.

## Critical instructions

1. **Always commit and push finished work.** When an implementation is done and verified, commit it to `main` and push to `origin` (`git push origin main`) in the same task. The user has granted standing authorization for this; don't ask again. Never leave verified work uncommitted or unpushed, and never push unverified work. If a push fails, report the error instead of working around it (no force-push or remote rewriting without explicit approval).
2. **Documentation is living and must always be current.** Every change updates the affected docs in the same commit: this `AGENTS.md`, `README.md` ("About this fork"), `Runtime/` docs and code comments. That includes new pitfalls, changed pins and versions, new workflows and anything you learned that the next agent needs. Remove or correct stale statements when you notice them, even when they're unrelated to your current change. A change with outdated docs is not done.

## Layout

- `Whisky/`: SwiftUI app (setup flow in `Views/Setup/`, menus in `Views/WhiskyApp.swift`).
- `WhiskyKit/`: Swift package with the core logic: bottles (`Whisky/`), Wine process and environment handling (`Wine/Wine.swift`), runtime install (`WhiskyWine/`), PE parsing.
- `WhiskyCmd/`: command-line tool. `WhiskyThumbnail/`: Quick Look thumbnail extension.
- `Runtime/`: `build.sh` builds the Wine runtime from source; `patches/` holds Wine patches (LGPL-2.1+).
- `scripts/build.sh`: builds the app ad-hoc signed and installs `/Applications/Whisky.app` (`--no-install` to only build).

## Runtime model

- The installed runtime lives in `~/Library/Application Support/com.isaacmarovitz.Whisky/Libraries` (`Wine/`, `DXVK/`, `winetricks`, `verbs.txt`, `WhiskyWineVersion.plist`). Bottles live in `~/Library/Containers/com.isaacmarovitz.Whisky/Bottles`. The bundle ID is kept from upstream so these paths stay compatible.
- **Primary runtime:** `Runtime/build.sh` builds Wine from CodeWeavers' CrossOver source plus `Runtime/patches/`, bundles Gcenx's x86_64 dylibs, Wine Gecko/Mono, DXVK-macOS and winetricks, and writes the CrossOver version (for example 26.3.0) into `WhiskyWineVersion.plist`. The previous `Libraries` is kept as `Whisky-Libraries-previous`.
- **Fallback runtime:** the in-app setup downloads Gcenx's Game Porting Toolkit build (Wine 7.7 + D3DMetal), DXVK-macOS and winetricks, pinned in `WhiskyKit/Sources/WhiskyKit/WhiskyWine/WhiskyWineRuntime.swift`. Wine 7.7 cannot run the current 64-bit Steam client.
- The app offers a runtime update only when the installed version is lower than `WhiskyWineRuntime.version`, so a source-built runtime (26.x) is never downgraded.
- Every downloaded input is pinned by URL and SHA-256. When bumping one, verify the new checksum from the actual download, and bump `WhiskyWineRuntime.version` if the in-app runtime changes.
- Wine 9+ runtimes ship `bin/wine` (WoW64); older ones ship `bin/wine64`. Use `Wine.wineBinary` / `Wine.wineBinaryName`; never hardcode either name.

## Build and verify

- Prerequisites: Xcode, Rosetta 2, Homebrew, SwiftLint (the Xcode build fails without `swiftlint`). `Runtime/build.sh` also needs `bison mingw-w64 freetype gnutls pkgconf` (installed automatically), about 6 GB in `~/Library/Caches/WhiskyFork/runtime`, and takes several minutes; run it in the background.
- App changes: `swiftlint --strict` must be clean, then `scripts/build.sh` must report `BUILD SUCCEEDED`. Launch the app and check for new crash reports in `~/Library/Logs/DiagnosticReports/Whisky-*.ips`.
- Runtime changes: check `Libraries/Wine/bin/wine --version`, create a fresh prefix with `WINEPREFIX=$(mktemp -d)/p wine wineboot -u`, and run `wine cmd /c ver`. Never use a prefix under `/tmp` itself (Wine refuses directories you don't own).
- Steam is the main end-to-end test: run `SteamSetup.exe /S` in a bottle, launch `C:\Program Files (x86)\Steam\steam.exe -cef-disable-gpu -cef-disable-gpu-compositing`, confirm the sign-in window draws (screenshot), and read `drive_c/Program Files (x86)/Steam/logs/bootstrap_log.txt` and `webhelper.txt`. Exit code 42 from Steam means it restarted itself after an update, not a failure.
- There is no automated test target. Exercise WhiskyKit logic with a throwaway SwiftPM executable that depends on `WhiskyKit` by local path, outside the repository, and delete it afterwards.

## Known pitfalls

- `data.getwhisky.app` (upstream Wine downloads and Sparkle appcast) is gone. Don't reintroduce dependencies on getwhisky.app infrastructure.
- Sparkle was removed: its separately signed framework can't load in an ad-hoc signed app (dyld "different Team IDs"). Any embedded third-party framework has the same problem; prefer source dependencies that compile into the app.
- Upstream release assets get renamed (Gcenx changed `-osx64` to `-macos-x64` on existing releases without changing the files). On a 404, look up the release's current asset list (`gh release view -R <repo> <tag> --json assets`) and confirm the SHA-256 still matches before updating the URL.
- `URLSession` download tasks delete their temporary file when the completion handler returns; move it inside the handler.
- Steam's Chromium web helper renders a black window on macOS. `Runtime/patches/0001-...` adds `--in-process-gpu`, but on CrossOver 26.3 (M1 Pro, macOS 27.2) the window stayed black until Steam was also launched with `-cef-disable-gpu -cef-disable-gpu-compositing`, which works. Keep the patch when updating the CrossOver source.
- x86 Wine depends on Rosetta 2, which Apple is winding down after macOS 27. Track this as a long-term risk.
- Kernel-level anti-cheat games won't run under any Wine; don't spend effort there.

## Conventions

- Match the existing Swift style; keep the GPL header on new source files. App-target files must be registered in `Whisky.xcodeproj/project.pbxproj`; files under `WhiskyKit/Sources` are picked up automatically, so put new logic there when possible.
- Remotes: `origin` is the user's fork (`amirasyraf/Whisky`), `upstream` is the archived original. The clone is shallow. See the critical instructions for committing, pushing and documentation.
- Credit reused work from other Whisky forks (for example Bourbon) in comments and the README, and respect their licenses.
