# Oblivios

**An unofficial ARM64 iOS port of The Elder Scrolls IV: Oblivion (2006 PC release, not Oblivion Remastered).**

Oblivios is a work-in-progress port of the original PC game to iPhone and iPad. This repository and its build pipeline target **iOS only**. Android APK builds are not supported or maintained here.

> This project does not include the game executable, game data, saves, or a complete game installation. You must provide files from your own legally obtained copy.

## Current release

**0.6 - Build 36 - DXVK / MoltenVK**

- Windows-hosted iOS build and IPA packaging completed.
- The package is unsigned and must be signed for installation.
- Build 36 restores the known-good Build 32 graphics path and contains a targeted DirectSound spatial-audio safety patch.
- Build 36 has not yet been verified on a physical iPhone after that audio patch. Audio is not claimed to be fixed.

[Download Build 36 from GitHub Releases](https://github.com/InfernumCat/OBLIVION-IOS/releases/tag/ios-v0.6-build36)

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

## Game files

Use your own legally obtained PC copy of the original 2006 release. Copy the required game files to the app's game-data location as described by the launcher. Do not commit or distribute `Data/` folders, BSA archives, game executables, DLLs, saves, or device Documents snapshots.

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

## Upstream and legal

**Original Android port / upstream source:** [ttom795/Oblivion_Android](https://github.com/ttom795/Oblivion_Android), a static recompilation of the original 2006 PC game for Android. Oblivios is an independent iOS adaptation based on that project; the upstream repository is the source reference, not an iOS release. This repository is unofficial and is not affiliated with or endorsed by Bethesda or ZeniMax.

The Elder Scrolls, Oblivion, Bethesda and related marks and game assets belong to their respective owners. Third-party components retain their own licenses; see the license files in their source directories.

**No project-wide open-source license has been assigned yet.** Public visibility does not grant permission to reuse or redistribute this project's code. Do not assume a license until one is added.
