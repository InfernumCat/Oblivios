# iOS port investigation (experimental)

Branch: `ios-moltenvk-experiment`

## Verified project architecture
- Recompiled Oblivion code is C/C++ in `gen/` and `runtime/`.
- Native runtime uses SDL2 to create a `SDL_WINDOW_VULKAN` window and event loop (`runtime/platform_sdl.c`).
- D3D9 bridge is routed through DXVK Native (`android/app/jni/dxvk`).
- Android build uses CMake, SDL2, DXVK and a `main` shared library; Java LauncherActivity handles folder selection/options and OblivionActivity loads native libs.
- DXVK WSI is currently SDL2-based but has Win32 types/headers (`HWND`, `HMONITOR`, `windows.h`) and Win32 compatibility assumptions.
- Existing Android touch controls are in `runtime/touch.cpp`; GAME_OBLIVION currently disables its virtual-pad overlay.

## Experimental setup performed
- Created branch `ios-moltenvk-experiment` from `main`.
- Cloned upstream MoltenVK into `third_party/MoltenVK`.
- No original tracked files changed at this stage.

## Likely iOS path
1. Build/package MoltenVK as an iOS XCFramework on macOS with Xcode.
2. Provide Vulkan loader/linking integration for iOS; no Android Vulkan loader or Android surface code.
3. SDL iOS window/surface must create a Metal-backed Vulkan surface (current DXVK WSI's SDL2+Win32 path is a major porting blocker).
4. Port/adapt DXVK WSI and Windows shim assumptions to UIKit/Metal surface and iOS window lifecycle.
5. Replace Android Java launcher with iOS app entry point, document picker/import, sandbox paths, settings and saves.
6. Enable touch/gamepad controls for Oblivion and test input mappings.
7. Compile and run on a real iPhone; Windows alone cannot build/sign an iOS app.

## Compatibility risk
DXVK Native requests core Vulkan 1.1 and requires instance extensions `VK_KHR_surface` and `VK_KHR_get_surface_capabilities2`; device extensions include `VK_KHR_swapchain` and `VK_KHR_image_format_list`. Many other extensions are optional. Actual compatibility must be established against MoltenVK's supported feature/extension set and any required features/limits. This is not yet validated by a build or runtime test.

## Tooling on the connected Windows machine
- Git, Python, Clang and Ninja are present.
- CMake, Android SDK/NDK environment, Java and adb were not found in PATH/environment at the time of check.
- Xcode/macOS is not available on this machine.

## Next steps
- Inspect exact Vulkan feature chain and extension requirements in DXVK adapter/device initialization.
- Check whether this SDL2 fork includes iOS UIKit backend and Vulkan integration.
- Determine the smallest portable WSI abstraction needed to avoid Win32 WSI on iOS.
- Prepare an iOS CMake/Xcode project skeleton only after the WSI and SDL surface path is established.

## Follow-up source inspection (2026-11-21)

### Confirmed SDL capability
This SDL2 checkout already includes UIKit and Vulkan backends (`src/video/uikit/SDL_uikitvulkan.m`, `SDL_uikitwindow.m`, `SDL_uikitmetalview.m`). UIKit's Vulkan surface creation uses `vkCreateMetalSurfaceEXT` or MoltenVK's `vkCreateIOSSurfaceMVK`. Therefore SDL itself is not the primary missing piece, although its iOS CMake branch must be enabled and built with Apple SDK/toolchain.

### Confirmed DXVK WSI blocker
The DXVK SDL2 WSI implementation (`src/wsi/sdl2/wsi_window_sdl2.cpp`) includes `<windows.h>` and uses HWND/HMONITOR in window operations. The CMake source list is Linux-platform DXVK Native with `DXVK_PLATFORM_LINUX`, and Linux utility sources are hardcoded. This will need an iOS-specific WSI/host-platform layer or a carefully adapted existing SDL WSI path; simply compiling with MoltenVK is insufficient.

### Vulkan extensions
DXVK instance extensions: `VK_KHR_surface` required; `VK_KHR_get_surface_capabilities2` optional. Device extensions: `VK_KHR_swapchain` required; `VK_KHR_image_format_list` required; most other extension flags are optional. Actual required Vulkan feature/format/limits still need audit, and MoltenVK compatibility cannot be declared proven until tested.

### Runtime host assumptions
The runtime SDL window already requests `SDL_WINDOW_VULKAN`; Android-specific fullscreen/display sizing and Java/native-window code are conditional. Android-specific paths also occur in `main.c`, `hud_screen.cpp`, `kernel32.c`, `touch.cpp`, and `d3d9_bridge.cpp`. iOS needs its own app entry/launcher, sandbox path and import/save flow; touch code currently explicitly disables the virtual-pad for `GAME_OBLIVION`.

### Toolchain limitation
CMake is not installed in common Windows/MSYS paths checked; current environment has Clang and Ninja but not Apple SDK/Xcode. No iOS compile has been attempted.

## Initial iOS scaffold (2026-11-21)

- Added `ios/README.md` with the intended app-launch/import/build integration sequence and explicit untested status.
- Added `ios/IOSBridge.h` and `.mm` prototype for UIKit document-folder selection and app sandbox paths. It is not yet wired to the runtime/app target; launch coordination and robust directory copy still need implementation.
- Updated `runtime/platform_sdl.c` so iOS builds request fullscreen SDL Vulkan window, alongside Android. This is a minimal platform conditional only; it has not been compiled.

These are scaffolding changes, not a functional iOS build. Keep the experimental branch isolated.

## Follow-up scaffold revision (2026-11-21)

- Reworked the UIKit bridge API to asynchronous folder selection: `ios_present_game_folder_picker(callback)`. The selected folder is copied into app-owned `Documents/Oblivion/Game` before success callback, and the bridge exposes default game/save paths. This avoids the previous invalid synchronous picker assumption.
- Updated `ios/README.md` to distinguish implemented scaffold from missing integration and testing.
- Still not wired into runtime/app target. File copy, launch flow, CMake/Xcode, DXVK WSI and device tests remain.

## Runtime entry scaffold (2026-11-21)

- Added `ios/main.m`, `ios/AppDelegate.h/.mm`: UIKit entry and launch flow that requests a game folder, then calls runtime with sandbox game/save paths.
- `runtime/main.c` now conditionally exports `lb_runtime_main` under `LB_IOS`, while non-iOS builds keep the existing `main`. This is an entry-point separation only; not yet wired to any build target and not compiled.
- The UIKit callback and runtime invocation are still experimental. SDL/UIKit threading and app lifecycle must be validated on macOS/device before treating this as launchable.


## Folder-import safety pass (2026-11-21)

- Reworked the UIKit picker import to stage into `Documents/Oblivion/Game.importing`.
- Import validates `Oblivion.exe` and `Data/Oblivion.esm` before promotion.
- Existing `Game` is preserved as `Game.previous` while the staged copy is promoted; if promotion fails and the destination is absent, rollback attempts to restore the prior directory.
- This avoids deleting the current imported game at the beginning of a copy. The import remains uncompiled/unverified on Apple SDK; UI error reporting and progress are still missing.


## SDL UIKit lifecycle source audit (2026-11-21)

Inspected bundled SDL2 UIKit implementation in `android/app/jni/SDL2/src/video/uikit` and `src/main/uikit`.

- `SDL_uikitappdelegate.m` runs `forward_main` from `postFinishLaunch` and enables `SDL_iPhoneSetEventPump(SDL_TRUE)` around it. This is SDL's expected iOS app entry lifecycle.
- `SDL_uikitevents.m` registers notifications for active/resign-active, background/foreground, terminate, and memory-warning states, forwarding them to SDL's app lifecycle callbacks while the event pump is enabled.
- UIKit Vulkan driver files and surface implementation are present in this SDL checkout.
- Our custom `ios/main.m` uses `UIApplicationMain` with `LBAppDelegate`, rather than SDL's `SDL_UIKitRunApp`/`SDLUIKitDelegate` path. Thus it currently bypasses SDL's standard delegate setup and event-pump activation. The prior suggestion to put runtime in a worker thread is premature and may conflict with UIKit/SDL main-thread requirements. Next launcher work should first align with SDL's UIKit entry/delegate flow and then integrate folder picker launch without losing SDL event-pump lifecycle. This is source inspection only; no iOS compile/device validation.
- No SDL2 source modifications were made.


## SDL UIKit entry point alignment (2026-11-21)

**Change made:** `ios/main.m` now calls SDL2's `SDL_UIKitRunApp(argc, argv, ios_launcher_main)` and no longer creates a separate `UIApplicationMain` using the prototype `LBAppDelegate`. This routes app startup through the bundled SDL UIKit delegate and event-pump lifecycle. The current `ios_launcher_main` intentionally returns immediately; runtime and picker integration are not yet connected.

**Source validation:** `SDL_UIKitRunApp` is declared in this repository's SDL2 `include/SDL_main.h`; its implementation in `src/video/uikit/SDL_uikitappdelegate.m` stores the callback/arguments, invokes `UIApplicationMain` with `SDLUIKitDelegate`, and `postFinishLaunch` enables SDL's event pump before invoking the callback. The prototype `ios/AppDelegate.mm` remains in the tree but is currently unused by `ios/main.m`.

**Checks:** Git status remains on `ios-moltenvk-experiment`; `git diff --check` passed (existing line-ending warning for `runtime/main.c`). This change is source-level only and has not been compiled with an iOS SDK.


## Launcher integration attempt (2026-11-21)

`ios/main.m` now calls the folder picker from SDL's `ios_launcher_main` callback, runs the UIKit main run loop in short slices until the asynchronous picker callback completes (avoiding a main-thread semaphore deadlock), then passes the copied game directory and `Documents/Oblivion/Save` to `lb_runtime_main`. The callback uses an Objective-C block, as required by the Objective-C typedef in `IOSBridge.h`.

**Unverified:** no iOS SDK/UIKit/Xcode is installed on the Windows host; the source has not been compiled. There is no complete iOS CMake/application target yet. Picker cancel/failure currently returns from SDL's main callback, which exits the app; retry/error UI remains to implement. Runtime, SDL initialization, Vulkan/MoltenVK, and DXVK integration remain unvalidated.


## First Apple-toolchain smoke target

Added an iOS simulator CMake launcher target (`ios/CMakeLists.txt`) that compiles the bundled SDL2 static library plus `ios/main.m` and `IOSBridge.mm`, packages them as a landscape iOS app bundle, and uses `LB_IOS_LAUNCHER_ONLY` to avoid pretending the runtime/DXVK are linked. Added `ios/Info.plist` and `.github/workflows/ios-launcher.yml` to run configure/build on macOS 15/Xcode for the arm64 simulator on manual dispatch or relevant branch changes.

This is a launcher-only smoke build, not the game. The Windows remote host has no CMake executable in PATH and no Apple SDK, so it cannot be configured or built locally. CI's first run is still pending and will be the first actual compile check.

## Current integration state (2026-11-22)

This section supersedes earlier scaffold-only status notes above.

- ios/main.m uses SDL's SDL_UIKitRunApp, presents the asynchronous folder picker, then calls lb_runtime_main(3, argv) with the imported game path and sandbox save path.
- OblivionLauncher now links OblivionRuntimeCore. The runtime target includes the DXVK D3D9 target and SDL2 static target, so the D3D9 bridge's Direct3DCreate9 reference resolves through the static DXVK dependency.
- DXVK is built as STATIC on Apple platforms and remains SHARED on Android. Apple CMake selects Darwin environment and UTF-8/wide-string implementations, uses SDL2-static, and consumes Vulkan headers through MoltenVKHeaders; the launcher force-loads the MoltenVK static archive.
- iOS runtime stderr is written to Documents/Oblivion/Save/log.txt.
- CI now configures/builds both arm64 iOS Simulator and arm64 iPhone device targets on macOS 15.

### Apple-target syntax checks completed on the Windows host

Using the available iPhoneOS SDK at D:\NXNativeWindows\sdk\iPhoneOS.sdk and Clang targeting arm64-apple-ios15.0:

- All 118 C++ translation units listed by the DXVK CMake target passed -fsyntax-only; the target's C source also passed.
- ios/main.m, ios/IOSBridge.mm, runtime/main.c, runtime/platform_sdl.c, runtime/d3d9_bridge.cpp, and runtime/hud_screen.cpp passed syntax-only checks.
- The Darwin UTF-8 conversion was additionally compiled and exercised with Cyrillic and accented text on the Windows host.

These are compiler syntax checks, NOT a CMake configure, object build, final link, simulator launch, or real-device test. CMake and Xcode are not available on this Windows machine. MoltenVK extension/feature compatibility, GPU rendering, app lifecycle under suspension, audio, and touch/controller behavior remain unverified.

Latest pushed branch head at the time of this note: 2e14fb2 (ios-moltenvk-experiment).
### Vulkan portability follow-up (2026-11-22)

MoltenVK's default configuration advertises VK_KHR_portability_subset. DXVK now conditionally enables that device extension when advertised, queries its feature and property structures, passes the supported portability features into vkCreateDevice, and logs minVertexInputBindingStrideAlignment. The Apple DXVK target defines VK_ENABLE_BETA_EXTENSIONS and places the MoltenVK Vulkan-Headers directory before DXVK's bundled Vulkan 1.2 headers, avoiding a mixed-version beta-header include.

After this change, all 118 DXVK C++ translation units and its C source passed another arm64-apple-ios15.0 syntax-only pass with VK_ENABLE_BETA_EXTENSIONS and Vulkan-Headers 1.4.363. The adapter and instance sources also passed syntax checks with beta extensions disabled, covering the Android/non-Apple preprocessor path. This still does not replace a real CMake build or runtime validation.

Latest pushed branch head: cc6ae5b.
### UIKit Vulkan and texture capability audit (2026-11-22)

- SDL's UIKit Vulkan implementation uses the static-loader lookup path through RTLD_DEFAULT and requests the platform surface extension; its Objective-C source passed an arm64-apple-ios15.0 syntax check.
- DXVK's SDL platform-extension provider merges SDL_Vulkan_GetInstanceExtensions into the instance create list. MoltenVK provides VK_EXT_metal_surface, so the UIKit CAMetalLayer surface path is represented in the instance extension list.
- Oblivion's DXT1/DXT3/DXT5 formats map to Vulkan BC1/BC2/BC3. DXVK checks actual Vulkan format features before reporting D3D9 format support, and MoltenVK derives textureCompressionBC from MTLDevice.supportsBCTextureCompression. BC availability is therefore hardware-dependent and must be checked on the target iPhone; no software BC decompression fallback has been added.

Latest pushed branch head: cc6ae5b.
### Portability-subset runtime guards (2026-11-22)

- `DxvkSampler` now forces `mipLodBias` to zero when `VK_KHR_portability_subset.samplerMipLodBias` is false, as required by the portability subset contract.
- D3D9 rasterizer state falls back from point polygon mode to solid fill when `pointPolygons` is false. This avoids creating an invalid pipeline on MoltenVK; the uncommon D3D9 point-fill visual mode is not emulated.
- Both modified translation units passed Apple-target syntax checks with `VK_ENABLE_BETA_EXTENSIONS` enabled and disabled. This validates both portability-subset and non-beta preprocessor paths, not object compilation or runtime behavior.

### Vertex stride alignment diagnostics (2026-11-22)

- `DxvkContext::bindVertexBuffer` now checks non-zero vertex strides against `minVertexInputBindingStrideAlignment` when the portability subset extension is enabled. The first violation is logged once with the actual stride and required alignment; no buffer data or stride is silently rewritten.
- `dxvk_context.cpp` passed Apple-target syntax checks with beta extensions enabled and disabled. Existing unrelated C++17 deprecation/non-trivial-memory warnings remain; no errors were reported.
- The repository does not contain Oblivion mesh/game assets, so actual stream-stride distributions cannot be proven offline. The new diagnostic is intended to settle this on the first real game run. It is not a runtime validation result.
### BC texture capability diagnostics (2026-11-22)

- D3D9 adapter initialization now checks optimal-tiling sampled-image support for BC1, BC2, and BC3 and emits a format-specific warning when a corresponding DXT texture family is unavailable. This makes a hardware limitation visible before asset loading instead of leaving it to appear as missing textures later.
- `d3d9_adapter.cpp` passed Apple-target syntax checks with portability beta extensions enabled and disabled. The checks emitted existing C++17 deprecation and non-trivial-memory warnings, but no compile errors.
- This is diagnostic only: no software BC decoder has been added, and support still needs confirmation on a real target GPU.