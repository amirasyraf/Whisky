<div align="center">

  # Whisky 🥃 
  *Wine but a bit stronger*
  
  ![](https://img.shields.io/github/actions/workflow/status/IsaacMarovitz/Whisky/SwiftLint.yml?style=for-the-badge)
  [![](https://img.shields.io/discord/1115955071549702235?style=for-the-badge)](https://discord.gg/CsqAfs9CnM)
</div>

## About this fork

Upstream [Whisky is no longer maintained](https://docs.getwhisky.app/maintenance-notice) and its Wine download host (`data.getwhisky.app`) is gone. This personal fork keeps it working:

- **Recommended runtime: build modern Wine from source.** `Runtime/build.sh` (adapted from [Bourbon](https://github.com/imichaelnorris/Bourbon)) builds Wine from CodeWeavers' open-source CrossOver 26.3 code, with a patch so Steam's window isn't black, and installs it into Whisky's `Libraries` folder (the previous one is kept as `~/Library/Application Support/Whisky-Libraries-previous`). This is required for the current 64-bit Steam client, which crashes on Wine 7.7. Launch Windows Steam with the arguments `-cef-disable-gpu -cef-disable-gpu-compositing`; without them its window stays black. Quit Whisky and any running Windows programs first:

  ```sh
  Runtime/build.sh
  ```

- **Fallback runtime:** if no runtime is installed, the setup flow downloads Wine 7.7 from pinned, SHA-256 verified upstream releases (see `WhiskyKit/Sources/WhiskyKit/WhiskyWine/WhiskyWineRuntime.swift`). It works for older games but not current Steam:
  - [Gcenx/game-porting-toolkit](https://github.com/Gcenx/game-porting-toolkit) 3.0-3 (Wine 7.7 + Apple D3DMetal 3.0; subject to Apple's GPTK license)
  - [Gcenx/DXVK-macOS](https://github.com/Gcenx/DXVK-macOS) v1.10.3-20230507
  - [winetricks](https://github.com/Winetricks/winetricks) 20260125
- Sparkle auto-updates are removed (the appcast is gone, and Sparkle's separately signed framework won't load in an ad-hoc signed build).

Build and install (Xcode and Rosetta 2 required; ad-hoc signed):

```sh
scripts/build.sh            # builds and installs /Applications/Whisky.app
scripts/build.sh --no-install
```

To change the runtime, update the URLs and checksums in `WhiskyWineRuntime.swift` and bump its `version`; existing installs are then offered the update.

<img width="650" alt="Config" src="https://github.com/Whisky-App/Whisky/assets/42140194/d0a405e8-76ee-48f0-92b5-165d184a576b">

Familiar UI that integrates seamlessly with macOS

<div align="right">
  <img width="650" alt="New Bottle" src="https://github.com/Whisky-App/Whisky/assets/42140194/ed1a0d69-d8fb-442b-9330-6816ba8981ba">

  One-click bottle creation and management
</div>

<img width="650" alt="debug" src="https://user-images.githubusercontent.com/42140194/229176642-57b80801-d29b-4123-b1c2-f3b31408ffc6.png">

Debug and profile with ease

---

Whisky provides a clean and easy to use graphical wrapper for Wine built in native SwiftUI. You can make and manage bottles, install and run Windows apps and games, and unlock the full potential of your Mac with no technical knowledge required. Whisky is built on top of CrossOver 22.1.1, and Apple's own `Game Porting Toolkit`.

Translated on [Crowdin](https://crowdin.com/project/whisky).

---

## System Requirements
- CPU: Apple Silicon (M-series chips)
- OS: macOS Sonoma 14.0 or later

## Homebrew

Whisky is on homebrew! Install with 
`brew install --cask whisky`.

## My game isn't working!

Some games need special steps to get working. Check out the [wiki](https://github.com/IsaacMarovitz/Whisky/wiki/Game-Support).

---

## Credits & Acknowledgments

Whisky is possible thanks to the magic of several projects:

- [msync](https://github.com/marzent/wine-msync) by marzent
- [DXVK-macOS](https://github.com/Gcenx/DXVK-macOS) by Gcenx and doitsujin
- [MoltenVK](https://github.com/KhronosGroup/MoltenVK) by KhronosGroup
- [SemanticVersion](https://github.com/SwiftPackageIndex/SemanticVersion) by SwiftPackageIndex
- [swift-argument-parser](https://github.com/apple/swift-argument-parser) by Apple
- [SwiftTextTable](https://github.com/scottrhoyt/SwiftyTextTable) by scottrhoyt
- [CrossOver 22.1.1](https://www.codeweavers.com/crossover) by CodeWeavers and WineHQ
- D3DMetal by Apple

Special thanks to Gcenx, ohaiibuzzle, and Nat Brown for their support and contributions!

---

<table>
  <tr>
    <td>
        <picture>
          <source media="(prefers-color-scheme: dark)" srcset="./images/cw-dark.png">
          <img src="./images/cw-light.png" width="500">
        </picture>
    </td>
    <td>
        Whisky doesn't exist without CrossOver. Support the work of CodeWeavers using our <a href="https://www.codeweavers.com/store?ad=1010">affiliate link</a>.
    </td>
  </tr>
</table>
