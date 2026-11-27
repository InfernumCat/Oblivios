# iOS port scaffold

## Source scaffolding added
- `main.m` / `AppDelegate.h` / `AppDelegate.mm`: UIKit app entry and minimal launch screen; presents folder picker and calls the runtime entry after import.
- `IOSBridge.h/.mm`: asynchronous Files folder picker, security-scoped access, copy selected folder into app-owned `Documents/Oblivion/Game`, callback with copied path, default save path `Documents/Oblivion/Save`.
- `runtime/main.c`: under `LB_IOS`, exports `lb_runtime_main(argc, argv)` instead of defining the native process `main`, so the UIKit app can invoke the runtime with sandbox paths. Other platforms retain their existing `main`.
- `runtime/platform_sdl.c`: iOS conditional requests fullscreen SDL Vulkan window, like Android.

## Not integrated / not verified
- These source files are not yet part of a build target. No Xcode project, iOS CMake toolchain, app bundle configuration, signing setup or CI workflow exists.
- The folder copy is a prototype; no file validation, progress, robust cleanup/retry or large-directory error UI.
- The app currently launches runtime from the picker callback. SDL/UIKit lifecycle, main-thread behavior and suspend/resume are unverified.
- DXVK SDL WSI still contains Win32 `HWND`/`HMONITOR` assumptions; iOS window/surface handling must be adapted.
- Vulkan/MoltenVK extension and feature compatibility has not been validated.
- No iOS build or device test has been performed. Windows does not have Xcode/iOS SDK; compilation must happen on macOS.

## Integration plan
1. Build an iOS target with UIKit entry sources and compile runtime with `LB_IOS`.
2. Connect the app lifecycle and folder-import result to the runtime; validate game files before launch.
3. Configure SDL2/UIKit/Vulkan and MoltenVK for device and simulator.
4. Adapt DXVK WSI/window/monitor code away from HWND/HMONITOR for iOS.
5. Add lifecycle suspension/resume, touch/controller controls, save export and diagnostics.
6. Build on macOS CI and test on a real iPhone.


## Folder import safety revision (2026-11-21)
- Import now copies into `Documents/Oblivion/Game.importing` first rather than deleting the active game directory before copying.
- The staged copy is checked for `Oblivion.exe` and `Data/Oblivion.esm` before replacing `Game`.
- Existing `Game` is moved to `Game.previous` during promotion and restored if promotion fails; the backup is removed only after successful promotion.
- This reduces the risk of a failed or wrong-folder import destroying the previously imported game. It remains an uncompiled UIKit prototype; error details are not yet shown in the UI and import progress is not reported.


## SDL UIKit lifecycle source audit (2026-11-21)

The bundled SDL2 UIKit backend was inspected directly under `android/app/jni/SDL2/src/video/uikit` and `src/main/uikit`.

- `SDL_uikitappdelegate.m` calls SDL's `forward_main` from `postFinishLaunch` on the UIKit launch path and enables SDL's iPhone event pump before that call. This is the SDL-supported app execution model.
- `SDL_uikitevents.m` registers UIKit active/resign-active, background/foreground, terminate, and memory-warning notifications and forwards them to SDL application lifecycle handlers when SDL's event pump is enabled.
- `SDL_uikitvideo.m` exposes UIKit Vulkan load/extension/surface functions; `SDL_uikitvulkan.m` is present in this checkout.
- Therefore, blindly moving `lb_runtime_main` to a worker thread is **not** the next safe fix: UIKit calls and SDL UIKit event processing are main-thread-sensitive, and the current custom `UIApplicationMain` bypasses SDL's normal delegate/event-pump setup. First integrate the launcher with SDL's UIKit entry/delegate path, then determine how the picker can be presented before runtime while keeping the event pump active. This needs Apple-platform compilation/testing.

No code was changed in SDL2 itself during this audit.


## SDL entry-point alignment (2026-11-21)

- `ios/main.m` now calls `SDL_UIKitRunApp(argc, argv, ios_launcher_main)` instead of creating a separate `UIApplicationMain` with `LBAppDelegate`. This aligns the entry point with SDL's bundled UIKit delegate/event-pump setup.
- `ios_launcher_main` currently returns immediately; the asynchronous Files Picker/runtime handoff is intentionally **not** wired yet. `AppDelegate.h/.mm` remain an earlier prototype and are not the entry point used by this `main.m`.
- This source-level change is not compiled on Windows. The exact SDL iOS target source list and picker/runtime callback integration remain to be established on an Apple toolchain.


**Entry-point update:** `ios/main.m` now uses `SDL_UIKitRunApp(argc, argv, ios_launcher_main)`, SDL's UIKit entry API. The callback currently exits immediately; Files Picker and `lb_runtime_main` are not wired in. The earlier `LBAppDelegate` prototype remains present but is not selected by the current entry point.


## Launcher-to-runtime integration attempt (2026-11-21)

`ios/main.m` now presents the folder picker from `ios_launcher_main`, keeps the UIKit main run loop pumping while the picker is asynchronous, receives the imported path, creates `Documents/Oblivion/Save`, and calls `lb_runtime_main(3, argv)` with game and save paths. The callback is an Objective-C block, matching `IOSBridge.h`'s Objective-C typedef. The runtime is invoked on the main thread after picker completion; no worker-thread assumption is made.

This is a source-level integration attempt only. It is not verified to compile or run: this Windows host has no iOS SDK/UIKit/Xcode, and the repository still lacks a completed iOS build target. Picker cancellation currently returns from the SDL app callback (so the app exits); retry UI and on-screen import errors remain unfinished. Vulkan/DXVK are not yet connected to this launcher.


## iOS simulator smoke-build target (2026-11-21)

- Added `ios/CMakeLists.txt` to build an iOS simulator **launcher-only** app bundle using the bundled SDL2 static library and UIKit/UniformTypeIdentifiers bridge sources.
- Added `ios/Info.plist` with app bundle metadata and landscape orientations.
- Added `.github/workflows/ios-launcher.yml`, which runs CMake/Xcode on `macos-15` for the arm64 simulator when manually dispatched or when relevant files change on `ios-moltenvk-experiment`.
- `LB_IOS_LAUNCHER_ONLY` makes this smoke target intentionally stop after folder import. It does **not** link Oblivion runtime or DXVK/MoltenVK; the purpose is to get a first Apple-toolchain compile of SDL/UIKit and the picker bridge.

This Windows host has no CMake executable in PATH, so the workflow cannot be locally configured or executed here. The first CI run will reveal any Xcode/CMake integration issues. This is a build scaffold, not a playable app.

## Current integration state (2026-11-22)

This section supersedes the earlier scaffold-only notes below.

- The app uses SDL's UIKit entry point, imports and validates the selected game folder, then enters lb_runtime_main with sandbox game/save paths.
- OblivionLauncher links the static OblivionRuntimeCore; that target depends on static DXVK D3D9 and SDL2. MoltenVK is force-loaded into the app.
- Apple CMake selects Darwin platform utility sources and SDL2-static; Android keeps its existing shared DXVK configuration.
- Runtime diagnostics are written to Documents/Oblivion/Save/log.txt.
- GitHub Actions is configured to build both the arm64 simulator app and arm64 iPhone app on macOS 15.

### What has been checked

With the iPhoneOS SDK and Clang targeting arm64-apple-ios15.0, syntax-only checks passed for all 118 DXVK C++ translation units in its CMake target, the DXVK C source, the iOS entry point and UIKit bridge, the runtime entry/platform files, and the D3D9/HUD bridge files.

### What is not yet proven

No full CMake configure, Xcode build, final app link, simulator boot, or real iPhone run has been completed from the Windows host. The syntax checks do not prove link correctness or runtime behavior. MoltenVK's required extension/feature coverage, actual Vulkan surface creation, rendering, suspend/resume, audio, and touch/controller input still require CI and device validation. Picker cancellation currently exits the app; retry/error UI and import progress remain unfinished.

Latest pushed branch head: 2e14fb2.
### Vulkan portability follow-up (2026-11-22)

MoltenVK's default configuration advertises VK_KHR_portability_subset. DXVK now conditionally enables that device extension when advertised, queries its feature and property structures, passes the supported portability features into vkCreateDevice, and logs minVertexInputBindingStrideAlignment. The Apple DXVK target defines VK_ENABLE_BETA_EXTENSIONS and places the MoltenVK Vulkan-Headers directory before DXVK's bundled Vulkan 1.2 headers, avoiding a mixed-version beta-header include.

After this change, all 118 DXVK C++ translation units and its C source passed another arm64-apple-ios15.0 syntax-only pass with VK_ENABLE_BETA_EXTENSIONS and Vulkan-Headers 1.4.363. The adapter and instance sources also passed syntax checks with beta extensions disabled, covering the Android/non-Apple preprocessor path. This still does not replace a real CMake build or runtime validation.

Latest pushed branch head: cc6ae5b.
### UIKit Vulkan and texture capability audit (2026-11-22)

- SDL's UIKit Vulkan implementation uses the static-loader lookup path through RTLD_DEFAULT and requests the platform surface extension; its Objective-C source passed an arm64-apple-ios15.0 syntax check.
- DXVK's SDL platform-extension provider merges SDL_Vulkan_GetInstanceExtensions into the instance create list. MoltenVK provides VK_EXT_metal_surface, so the UIKit CAMetalLayer surface path is represented in the instance extension list.
- Oblivion's DXT1/DXT3/DXT5 formats map to Vulkan BC1/BC2/BC3. DXVK checks actual Vulkan format features before reporting D3D9 format support, and MoltenVK derives textureCompressionBC from MTLDevice.supportsBCTextureCompression. BC availability is therefore hardware-dependent and must be checked on the target iPhone; no software BC decompression fallback has been added.

Latest pushed branch head: cc6ae5b.
## Current implementation status (2026-11-24; supersedes older scaffold-only statements)

The older paragraphs above describe the initial 2026-11-21/22 scaffold and are historical, not the current build state.
- A full iPhoneOS ARM64 app target now exists and links OblivionRuntimeCore, SDL2, DXVK D3D9 and MoltenVK. The local Windows build path is documented in the repository-root `IOS_WINDOWS_BUILD.md`.
- The supported build is performed on the user's connected Windows PC with the local iPhoneOS SDK/LLVM toolchain; it produces an unsigned IPA for the user to sign locally. Do not assume Xcode/macOS or cloud CI is required for the current build route.
- A real iPhone run has reached `RUNTIME: GAME ENTRY CALL`, after game data, DLL/EXE loading, SDL and Vulkan initialization. The latest user-provided log then reports SIGBUS at `0x7000000000`, with stack frame `f_498340 + 2888`. Exact root cause remains unknown; see `../PORT_IOS_INVESTIGATION.md` and `../AGENT_HANDOFF.md`.
- Do not treat old statements above that no iOS build target exists or that no iPhone run has happened as current facts.
- For agent onboarding, read `../AGENT_HANDOFF.md` first. Do not make source changes without documenting them in the same work pass.
