# Oblivios

**An unofficial ARM64 iOS port of The Elder Scrolls IV: Oblivion (2006 PC release, not Oblivion Remastered).**

Oblivios is a work-in-progress port of the original PC game to iPhone and iPad. This repository and its build pipeline target **iOS only**. Android APK builds are not supported or maintained here.

> This project does not include the game executable, game data, saves, or a complete game installation. You must provide files from your own legally obtained copy.

## Current local build

**0.6 - Build 36 - DXVK / MoltenVK**

- Windows-hosted iOS build and IPA packaging completed.
- The package is unsigned and must be signed for installation.
- Build 36 restores the known-good Build 32 graphics path and contains a targeted DirectSound spatial-audio safety patch.
- Build 36 has not yet been verified on a physical iPhone after that audio patch. Audio is not claimed to be fixed.


## Platform and architecture

- **Platform:** iOS ARM64, minimum iOS 27.0
- **Build host:** Windows, using a local iPhoneOS SDK and LLVM/Clang toolchain
- **Graphics:** Direct3D 9 -> DXVK -> MoltenVK -> Metal
- **Audio:** SDL/CoreAudio output with a DirectSound software mixer
- **Input:** virtual XInput-compatible controls, multitouch movement/look controls, and UIKit haptics
- **Bundle ID:** `com.oblivion.port`
- **App executable:** `OblivionLauncher`

Some source directories retain their original Android-oriented names because Oblivios reuses SDL2 and DXVK code. They are shared implementation sources, not a supported Android application target.

The DXMT and standalone D3D9-to-Metal experiments are not part of the Build 36 release and are not documented as production-ready backends.

## Build locally on Windows

The project is built locally on Windows; a Mac or Mac CI runner is not required by this workflow. Install/configure the Windows iOS SDK, LLVM/Clang, CMake and Ninja used by the project.

Build the next DXVK-based iOS version:

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File tools/build-ios-windows.ps1 `
  -D3D9Backend DXVK `
  -BuildNumber 37 `
  -BuildDir build/ios-windows-oblivios-next `
  -Jobs 8 `
  -NoPackage
```

After verifying the app bundle, package the unsigned IPA:

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File tools/build-ios-windows.ps1 `
  -D3D9Backend DXVK `
  -BuildNumber 37 `
  -BuildDir build/ios-windows-oblivios-next `
  -Jobs 8 `
  -ForcePackage
```

Unsigned IPAs are not directly installable. Sign the package with your own Apple signing identity and install it using a compatible sideloading workflow.

## Game files and excluded materials

This repository intentionally excludes the original game executable, DLLs, `Data/` directory, archives, textures, meshes, sounds, videos, saves, and other game assets. The user must provide a legally obtained PC copy locally.

The static-recompiler output is also **not repository source**: `tools/regen_gen.py` creates local `gen/` C files and `analysis/` data from the user's own `Oblivion.exe` and required DLLs. These directories are ignored by Git and must never be committed, uploaded, or redistributed. A locally built IPA contains compiled game-derived code, so it is not a public release artifact and must not be uploaded to GitHub Releases without appropriate rights.

Do not commit game files, generated recompilation output, local saves, device Documents snapshots, or an IPA containing game-derived code. The `.gitignore` has explicit protections for these paths and file types.

## Controls

| Input | Action |
|---|---|
| Left stick | Move |
| Right trackpad | Look / camera; short tap clicks |
| A | Activate |
| B | Menu / journal |
| X | Ready weapon |
| Y | Jump |
| LB | Run |
| RB | Cast spell |
| LT / RT | Block / attack |
| L3 / R3 | Sneak / change camera |
| D-pad | Hotkeys 1-4 |
| Back / Start | Wait / pause |

Controls and layout are still being tuned on-device.

## Known status

- Build 32 is the last user-confirmed graphics baseline.
- Build 36 has passed Windows build, IPA ZIP integrity, and ARM64 package checks.
- Physical-device verification of Build 36 is pending; audio is not yet confirmed fixed.
- The DirectSound/COM audio path remains under investigation.
- Known issues and prioritized future work are tracked in [docs/KNOWN_ISSUES_AND_ROADMAP.md](docs/KNOWN_ISSUES_AND_ROADMAP.md).
- This is experimental software; crashes, missing sounds, and rendering issues are expected.

## Licensing, upstream and trademarks

**Upstream:** [ttom795/Oblivion_Android](https://github.com/ttom795/Oblivion_Android), the original Android static-recompilation project. Oblivios is an unofficial iOS adaptation and is not affiliated with or endorsed by Bethesda, ZeniMax, or their affiliates.

**License status:** the repository does not have a project-wide open-source license. Some code is upstream and/or game-derived, and the necessary reuse permissions have not been established. We therefore do not apply MIT/GPL/Apache to the whole repository. `LICENSE.md` is a rights notice, not an open-source license. Do not redistribute source or game-derived binaries as an open public release until the required permissions are obtained.

The app icon has been replaced with original Oblivios artwork; its copyright remains with the project maintainer and no separate reuse license is granted yet. No official Oblivion/Bethesda/ZeniMax logo or game-cover artwork is used as the app icon. See [Licensing and assets](docs/LICENSING_AND_ASSETS.md) and [Third-party notices](THIRD_PARTY_NOTICES.md) for scope, dependency notices, and the release gate.
