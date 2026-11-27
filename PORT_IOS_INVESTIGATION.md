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
## Current device crash evidence — 2026-11-24 (latest user-provided log)

This entry supersedes older assumptions that the current blocker is the launcher, picker, missing Documents directory, or an uninitialized Vulkan surface.

The user supplied a complete fresh `Documents/Oblivion/Save/log.txt` from the build installed after the local Windows build at approximately 11:07. It records successful runtime entry, readable Oblivion game data/BSA files, successful DLL and EXE loading, SDL window and input initialization, Direct3DCreate9, MoltenVK/Vulkan initialization and Apple A18 GPU discovery. Execution reaches `RUNTIME: GAME ENTRY CALL`.

The log then records:
- `signal=10 code=1 fault_address=0x7000000000` (SIGBUS).
- This equals the base returned by the earlier 4 GiB `mmap(MAP_PRIVATE | MAP_ANONYMOUS | MAP_NORESERVE)`.
- Host backtrace: `f_498340 + 2888`, `f_4052F0 + 156`, `f_40DF80 + 9932`, `f_98769C + 3160`, followed by `rt_call`, `lb_runtime_main`, `ios_launcher_main`.

**Established:** crash occurs after game entry and observed Vulkan setup; fault address equals the guest mmap base.
**Not established:** mmap allocation itself is defective, MAP_NORESERVE is the cause, or which guest instruction/source operation faults. Do not make a speculative mmap change. Symbolicate/disassemble `f_498340 + 2888` using the exact matching ARM64 executable/build symbols, then trace guest memory access and protection/commit behavior.

Earlier local files under `logs/device/iphone-current-20261124` had timestamps 10:50–10:51 and predate the 11:07 IPA; they are stale for this repro. The previous syslog capture ended around 11:15:08 before the actual crash. Old .ips reports are not evidence for this fresh run. The fresh log was pasted by the user; the PowerShell collector gathers syslog and crash reports but does not currently export app Documents/Save/log.txt.

No new IPA is needed for source-level investigation. Do not ask the user to repeat the reproduction until a concrete patch or missing diagnostic justifies it.


## Targeted guest-pointer investigation — 2026-11-24, 11:40

The fresh log's fault_address=0x7000000000 equals MEM, the base of the 4 GiB guest address mapping. Static source inspection found a plausible guest-level null dereference:

- gen/exe_06.c: f_498340 calls f_71B290 at guest return address 0x49864C.
- gen/exe_32.c: f_71B290 has eax = TL32(esi); edx = TL32(eax);. If the first guest read returns zero, the second read targets guest address zero, producing host address MEM and tripping the null-page guard.
- The previously logged ESI=0x00010010 is not proven to be the register value at the fault: generated C keeps registers in locals between SPILL() points. Likewise, f_498340 + 2888 from the backtrace is a caller return address, not definitive fault-PC symbolication.

Temporary diagnostics were added locally to generated sources (not a functional fix): gen/exe_35.c logs the object's vtable after initialization and after f_76A1C0; gen/exe_32.c logs ESI and the first object dword immediately before the second dereference and spills current guest registers. Backups are adjacent .bak-before-null-deref-diag-20261124 files. These generated edits must be preserved for the next test; do not run code regeneration before collecting logs.

Next evidence needed from the diagnostic run:
1. Whether f_769BE0 initializes the object at a low guest address and what vtable value it writes.
2. Whether f_76A1C0 or intervening code clears/overwrites that vtable.
3. At f_71B290, the actual fault-time ESI and first dword (M32(ESI)).
4. The saved ARM64 PC and current guest registers after the new SPILL().

Do not change mmap size, MAP_NORESERVE, or null-guard size speculatively. A functional fix depends on whether the object was never initialized, was overwritten, or a bad pointer was passed.


## Diagnostic build result

The diagnostic-only generated-source changes compile successfully. The first compile attempt failed only because stderr was not declared in the generated translation units; stdio.h was added to gen/exe_32.c and gen/exe_35.c, and the local Windows build then completed with exit code 0.

Unsigned IPA: build/ios/OblivionLauncher-windows-unsigned.ipa
SHA-256: c5da171e24451f9f0f416ffd94f999435fccb4ff244b9624468c8358c9bbeefb
Size: 78,914,721 bytes. ZIP integrity check passed. The packaged executable contains all three IOS_DIAG markers. ARM64 iOS 27.0, bundle com.oblivion.port, version 0.6 (6).

No functional fix is confirmed. The IPA is unsigned and has not been installed. Next step is a local Impactor install, one reproduction of the crash, then read the fresh app Save/log.txt and inspect IOS_DIAG lines before changing allocator or object-lifetime code.


## Follow-up log analysis and unconditional call-path tracing — 2026-11-24

The latest device log (app container 75F72699-FAEB-4078-B983-CBECE419357B, 11:45:09) reproduces the same SIGBUS at 0x7000000000 immediately after GAME ENTRY CALL. The launcher, game file probes, PE loads, SDL, D3D9, MoltenVK, and Apple A18 GPU setup all complete.

The previous diagnostic build contained conditional logging in f_71B290. No IOS_DIAG lines appeared in the supplied Save/log.txt. Source audit confirms this is the correct destination: ios/main.m first opens oblivion-runtime.log, then runtime/main.c reopens stderr to <save_dir>/log.txt before runtime starts. Therefore the missing lines are not due to the diagnostics being routed to the other log. The old condition may not have matched, or execution may not have reached that instruction.

New unconditional instrumentation:
- Caller-side markers immediately before and after f_71B290(c) in gen/exe_06.c, f_498340.
- Callee-entry marker at f_71B290 entry in gen/exe_32.c.
- Unconditional marker after the first guest read and before the second guest read.
- Existing f_769BE0 / f_76BD40 object/vtable markers retained.

Fresh diagnostic IPA rebuilt locally, successfully:
build/ios/OblivionLauncher-windows-unsigned.ipa
SHA-256: 2af099ca43f8e04c910ae1544e7966f09663dc5a6698912c99c11263adc3d4a7
Size: 78,914,721 bytes; ARM64 iOS 27.0; bundle com.oblivion.port; version 0.6 (6). Unsigned by design. No functional fix is claimed.

Interpretation of next run:
- No caller-before marker: crash precedes the call site in f_498340 or this IPA was not installed.
- Caller-before but no callee-entry: investigate call/dispatch/host transition.
- Callee-entry but no DEREF: inspect f_71B290 control flow and exact fault PC.
- DEREF with first=0: second TL32(0) is the direct null dereference hypothesis.
- DEREF with nonzero first: inspect the exact guest address and saved ARM64 PC; do not assume null pointer.
- Caller-after: f_71B290 returned, so the fault is later in f_498340.


## Exact SIGBUS instruction and B42154 initialization tracing — 2026-11-24

The latest device log (container A4729461-452C-464A-8E44-51DFBB71FA3A, 11:53:24) contains all four unconditional markers:
- CALLER before f_71B290
- ENTER f_71B290
- DEREF f_71B290 (first=00a7f50c)
- CALLER after f_71B290

Therefore f_71B290 completes and returns. The crash is later in f_498340.

The exact matching local ARM64 executable was symbolicated/disassembled:
- Local Mach-O symbol: _f_498340 = 0x10351a214.
- Crash context: ARM64 PC=0x1036731f0, LR=0x103672f88.
- The LR matches the return address after the caller-side fprintf in this function with ASLR slide 0x1580000. The interrupted PC therefore maps to link-time 0x10351b1f0, f_498340 + 0xfdc.
- Instruction at 0x10351b1f0: `ldr w9, [x12, x13]`.
- Crash register dump has x12=0x0000007000000000 and x13=0. This is a guest read at guest address zero, translated to the base of the guest 4 GiB mapping, where the null guard causes SIGBUS.

The matching generated guest code is in gen/exe_06.c, label L_49871B (around line 6315):
```c
eax = TL32(0xB42154u);
ecx = TL32(eax);
edx = TL32(ecx + 0x28u);
```
The first read obtains global pointer B42154; it is zero. The next TL32(eax) dereferences guest address 0. This is now an exact null guest-pointer diagnosis, not an mmap-allocation diagnosis and not a failure inside f_71B290.

Initialization path audit:
- f_498340 calls f_76BD40 at guest return address 0x49851E, before the later failing code.
- f_76BD40 calls f_761DF0.
- f_761DF0 is the only direct writer/initializer found for global B42154 in generated code; it may install the result of an indirect initialization call or take its failure/cleanup path.
- gen/exe_36.c also clears B42154 in cleanup path f_7645C0.
- Static evidence does not yet explain why B42154 remains zero at the later use. Do not patch around the null dereference or change mmap/guard behavior until the initialization trace identifies the failure.

New diagnostic-only instrumentation:
- gen/exe_06.c logs B42154/B42150/B42158 immediately before and after f_76BD40 and immediately before the failing dereference.
- gen/exe_35.c logs f_761DF0 entry, successful global install, normal/failure exit, and f_76BD40 entry/return.
- Backups: gen/exe_06.c.bak-before-B42154-init-diag-20261124 and gen/exe_35.c.bak-before-B42154-init-diag-20261124.
- No functional fix is claimed.

New local unsigned IPA:
- build/ios/OblivionLauncher-windows-unsigned.ipa
- SHA-256: af722d7c94057b9bf6a4d3f7914d7364953838b88cfb6de5291d1638161722cd
- Size: 78,914,721 bytes
- ZIP integrity: OK
- ARM64 iOS 27.0, bundle com.oblivion.port, version 0.6 (6), unsigned for local Impactor signing.
- Packaged executable contains 15 IOS_DIAG markers.

Next device test: install this IPA via Impactor, reproduce once, and provide the fresh Documents/Oblivion/Save/log.txt. Read the f_761DF0/f_76BD40/B42154 markers first. Do not regenerate gen/ or restore the backups before that log is collected.


## Android/iOS runtime parity audit — 2026-11-24

См. подробный отчёт `ANDROID_IOS_RUNTIME_PARITY_AUDIT.md`.

Ключевые результаты:
- Android и iOS targets используют один общий `gen/` и `runtime/`.
- Android компилирует generated code с `-O2`, iOS — с `-O1`; это пока только проверяемое расхождение.
- Отсутствие маркеров `f_76BD40` объяснено штатной веткой `f_498340`: нулевой результат `f_4980D0` ведёт на `L_498566` и обходит вызов инициализатора.
- `B42154` записывается в `f_761DF0` через `f_76BD40`, а cleanup `L_7645C0` его очищает.
- Дополнительно выявлены timing differences: Android VSync interval ONE и guest-thread affinity; iOS immediate presentation и стандартный scheduler.

Root cause нулевого `B42154` пока не доказан. Никаких runtime/gen изменений и новых IPA на этом этапе нет.


## External upstream parity correction — 2026-11-24

Эталон — официальный GitHub upstream ttom795/Oblivion_Android release 0.2.2, а не Android-папка локального форка. Пользователь подтвердил одинаковые `Oblivion.exe` и `Data` на Android и iOS.

SHA-1 сравнение с upstream: генератор `lift.py/discover.py/regen_gen.py`, `lift_prelude.h`, `heap.c`, Android CMake совпадают. Dispatch code `rt_call/rt_call_ic` также совпадает; отличие `dispatch.c` только host thread ID logging. Поэтому dispatch regression не подтверждён.

Подтверждённое compile difference: upstream Android `-O2`, iOS `-O1`. Generated `gen/` отсутствует в upstream repo, прямой diff generated C невозможен.

Новый узкий путь расследования: `f_4980D0` вызывает `f_763DE0` и использует return `B42160`; ноль объясняет обход `f_76BD40`. Проверять создание/состояние `B42160/B42158`, а не добавлять очередные маркеры вокруг `f_76BD40`. Полный отчёт: `ANDROID_IOS_RUNTIME_PARITY_AUDIT.md`.


## Allocator failure after successful D3D9 creation — 2026-11-24

Existing iPhone runtime log proves DXVK/MoltenVK creates a Vulkan instance and enumerates Apple A18 after `Direct3DCreate9(32)`; the instance is then destroyed before SIGBUS in `f_498340`. Static code shows `f_763DE0` creates the D3D9 interface and then requests a 0x14-byte game object via `f_401F00 -> f_401AA0(B02020)`. On allocation failure it Releases the D3D9 interface and leaves `B42160=0`; `f_498340` skips `f_76BD40`, so `B42154` remains zero and later faults.

Leading root cause is now the game allocator's 0x14-byte request, not missing Vulkan/D3D9. The initial 256 MiB guest VA reservation succeeds; the exact B02020 pool/free-list vs `f_9816F9` fallback failure remains to be established. Do not mask null or change heap sizes. See `ANDROID_IOS_RUNTIME_PARITY_AUDIT.md`. No code changes or IPA build in this pass.


## 2026-11-24: allocator return-path audit (f_401260 / f_401AA0 / f_401830)

Further static tracing narrowed the active-pool path:

- The global allocator constructor is `f_9D7E40` in `gen/exe_60.c`. It passes `A2FC24 << 20` as the pool capacity to `f_401260(B02020, capacity)`, then registers `f_A16400` for cleanup.
- `f_401260` stores the requested capacity at `B02020+0x0C`, initializes pool bookkeeping (including used/peak counters and tree/free-list metadata), obtains the backing region through the allocator object's virtual method, and initializes its metadata arrays. The prior device log's successful 256 MiB `VirtualAlloc` is consistent with this constructor's initial backing-region request.
- `f_401AA0` has two distinct paths. If `[allocator+0x0C] == 0` it delegates directly to `f_9816F9`. Otherwise it locks `B32B80`, searches the small-block bins / free-tree, and either splits a free block, allocates from the current bump region, or asks `f_401830` to grow the pool.
- The direct bump-region branch (`L_401CE9`) returns `[allocator+0x18] + [allocator+0x10] + 8` and advances the used counter. It does not itself return null. Therefore, for the 20-byte D3D wrapper request, a null return on an initialized pool points to the grow path, not simply to the 20-byte size calculation.
- `f_401830` calls the pool's virtual grow method (vtable slot `+8`). A zero result with the allocator's zero sentinel takes `L_4018CA` and returns zero; a successful grow returns the new region. This is the only active-pool null-return route identified so far.
- `f_A16400` resets `B02020` to its default allocator vtable during cleanup; it is not part of the startup failure path.

**Current conclusion:** the earlier generic suspicion of a failed 20-byte allocation is now narrowed further: if the pool constructor ran as logged, the failure is most likely that the 256 MiB pool had no room left and its grow callback returned zero, or that the pool's used/backing metadata was already invalid. This is not yet proven because the captured runtime log does not expose `B02020+0x10/+0x18/+0x0C` at the failing call, nor the grow callback's return value. Do not patch allocator behavior or enlarge the pool without those values.

### Next evidence-driven checks

1. Resolve the actual runtime value of `A2FC24` and confirm the 256 MiB log event maps to the `f_401260` constructor, not an unrelated reservation.
2. Trace the vtable target used by `f_401260` for initial backing allocation and by `f_401830` for growth; identify the corresponding guest `VirtualAlloc` wrapper and whether growth is capped by `A2FC24`.
3. Inspect startup allocation volume/order before `f_763DE0` and check whether the pool can plausibly consume its full configured capacity before the D3D wrapper is created.
4. If static analysis cannot establish the failing condition, one targeted instrumentation pass should capture only pool capacity, used offset, backing pointer, free-tree root, grow callback target/result, and allocation size at `f_401AA0` / `f_401830`. Avoid repeated diagnostic IPA builds.

No runtime/gen source changes and no IPA build were made in this pass.


### 2026-11-24: PE data confirms pool capacity and resolves its vtable

The original unpacked executable was inspected directly (analysis/Oblivion_unpacked.exe), mapping PE virtual addresses to .rdata:

- A2FC24 = 256 (decimal), so f_9D7E40 requests exactly 256 MiB for the B02020 pool. This is not an inferred value.
- A2F810 contains the pool vtable: [0]=0x00401540, [1]=0x00401170, [2]=0x00401480, [3]=0x00401720.
- The initial-region method 0x00401170 passes (base=0, size, allocation flag 0x1000, protection 4) to the dynamic A28080 API. This matches the captured 256 MiB VirtualAlloc event, although the exact runtime target behind A28080 should still be confirmed from the import-resolution log.
- The pool growth method 0x00401480 is wrapper f_401480, which forwards the requested size to f_9816F9. That routine calls the allocator function pointer at A28194 and has explicit null-return handling. Therefore, after the initial 256 MiB pool is exhausted, growth depends on this separate guest allocator path; the host gmalloc exhaustion log is not sufficient to rule it out.
- The vtable [3] entry 0x00401720 is a virtual dispatch wrapper for the method at vtable offset +8; the call site in f_401830 uses that same offset for growth. The pointer values above were read from executable data, not guessed from function names.

This establishes a concrete capacity boundary: the pool starts with 256 MiB and its overflow path falls back through A28194 -> f_9816F9. The remaining unknown is whether the failing request occurs because the 256 MiB region is genuinely exhausted, because the growth allocator fails, or because the pool's used/base metadata is corrupt. The existing iPhone log does not record those fields, so the distinction remains open.


### 2026-11-24: allocator fallback imports resolved against the PE import table

The PE import directory confirms the two allocator callbacks:

- A28080 is KERNEL32.dll!VirtualAlloc.
- A28194 is KERNEL32.dll!HeapAlloc.
- A28118/A2811C are KERNEL32.dll!LoadLibraryA/GetProcAddress, used by the D3D9 path.

The local iOS HeapAlloc shim in runtime/kernel32.c routes ordinary/process-heap allocations through gmalloc (or pheap_alloc, which itself calls gmalloc). gmalloc logs "guest heap exhausted" if its fixed guest heap limit is reached. The recovered iPhone log contains no such line. This makes a simple guest-heap exhaustion in the pool-growth callback less likely, but does not eliminate it: the captured log may not include every relevant event, and a bad heap handle/allocator state or a different early-return condition still needs to be checked.

The next useful diagnostic is now very narrow and does not require per-function tracing across the game: capture the B02020 pool fields (capacity +0x0C, used +0x10, backing base +0x18, free-tree root +0x24) immediately before the 20-byte request, plus the result from the vtable +8 HeapAlloc growth callback. This single observation distinguishes pool exhaustion, corrupted pool metadata, and fallback allocation failure. No source behavior was changed and no IPA was built.

## 2026-11-24: single-pass allocator diagnostic IPA

Static control-flow analysis confirms that the B02020 pool is initialized with a 256 MiB capacity (A2FC24=256, shifted by 20), a separate backing base from VirtualAlloc, and a zeroed used-offset field. For a small allocation, f_401AA0 should take its in-pool bump path whenever used + aligned_size + 8 <= capacity. It only reaches the fallback allocator when the pool is uninitialized/exhausted or its free-space metadata directs it to grow. The existing iPhone log does not show the pool fields at the failing D3D9 wrapper allocation, so no allocator behavior change is justified yet.

A single targeted diagnostic build was produced locally. Instrumentation is observational only:

- IOS_POOL_INIT logs B02020 capacity, used offset, backing base, roots and the GlobalMemoryStatus-derived physical-memory value after initialization.
- IOS_POOL_ENTER logs size/flags and pool fields for B02020 allocations up to 32 bytes.
- IOS_POOL_ALLOC logs the result and pool fields after the f_401F00 wrapper allocation.
- IOS_HEAPALLOC logs failed HeapAlloc calls and large allocator-metadata requests, including guest caller return address.

The generated executable includes rt.h so LOG expands to the runtime's normal logging path. runtime/kernel32.c and gen/exe_00.c have timestamped .diagbak-20261124 backups. No allocator semantics, heap sizes, VirtualAlloc ranges, or optimization levels were changed.

### Diagnostic build artifact

- Local Windows output: build/ios/OblivionLauncher-windows-unsigned.ipa
- SHA-256: 264415bbc3ecd7d2a8d02ec083485a2153f86c1677470859fa638c0bb80a9c58
- Size: 78,914,729 bytes
- Bundle/version: com.oblivion.port / 0.6 (6); ARM64 iOS 27.0; unsigned
- Archive integrity: zipfile.testzip() == None; executable contains all four diagnostic marker strings.

This is a diagnostic IPA, not yet a verified working game build. It is the one targeted run needed to distinguish an uninitialized pool, a consumed 256 MiB pool, corrupt free-space metadata, or a HeapAlloc growth failure. Once its device log is available, remove the temporary instrumentation and apply only the evidenced fix before producing the release candidate.


## 2026-11-24: iOS display-orientation correction

The latest iPhone runtime log reported `platform: window 393x852`, while the app's Info.plist allows landscape only. SDL UIKit normalizes the created SDL window to the supported orientation, but `runtime/platform_sdl.c` previously passed the pre-normalization `SDL_GetDesktopDisplayMode` dimensions to `user32_set_screen`. As a result, guest `GetSystemMetrics(SM_CXSCREEN/SM_CYSCREEN)` could report portrait dimensions while D3D mode enumeration used the actual landscape SDL window. This is a concrete host/guest display-size mismatch consistent with the false return from `f_4980D0` and the subsequent uninitialized `B42154` path.

Fix applied: after `SDL_CreateWindow`, query `SDL_GetWindowSize(g_window, &w, &h)`, reject non-positive dimensions, and only then call `user32_set_screen(w, h)`. The platform log now explicitly labels these as actual SDL window dimensions.

Build verification: Windows-hosted iOS ARM64 build succeeded; IPA size 78,914,729 bytes; SHA-256 `d82e0717c7624bba8c0eaa09795f9ad507024638159b38ba4459a80352853aab`; Mach-O ARM64, minimum iOS 27.0, bundle `com.oblivion.port` 0.6 (6). `verify_ipa.py` passed its structural checks and `git diff --check` passed. This is a candidate fix, not yet confirmed on-device; do not describe the game as working until it reaches the menu.


## 2026-11-24: D3D9 desktop-mode / SDL-window mismatch

The previous iPhone log contains an explicit mismatch: DXVK/MoltenVK's native adapter mode reports `393x852` (panel-native portrait dimensions), while the app is configured for landscape and `EnumAdapterModes` is generated from the SDL window dimensions. `f_4980D0` validates the selected game mode against the enumerated mode list; a desktop mode that is not in that list can make the routine return false, after which `f_498340` skips `f_76BD40` and leaves `B42154` null. This explains the failure path better than the earlier allocator hypothesis.

Fix applied in `runtime/d3d9_bridge.cpp`: on iOS, `B_IDirect3D9_GetAdapterDisplayMode` now reports the SDL window dimensions (same source as `mode_count` / `EnumAdapterModes`), instead of forwarding the host adapter's native panel mode. Android/desktop behavior is unchanged. A diagnostic log line `GetAdapterDisplayMode iOS window mode WxH (host mode ignored)` identifies the selected source. The previous `Direct3DCreate9 result` diagnostic remains.

### Build after D3D9 mode consistency fix

- Windows-hosted local build succeeded; exit code 0.
- IPA: `build/ios/OblivionLauncher-windows-unsigned.ipa`
- Size: 78,914,729 bytes.
- SHA-256: `80b0f2d3681bd1b4cdf2346211f8b8985b1687612092dcf9be8d26db180ece3a`
- ARM64 Mach-O, bundle `com.oblivion.port`, version 0.6 (6), minimum iOS 27.0; unsigned for local Impactor signing.
- `verify_ipa.py` passed; `git diff --check` passed.
- This is a candidate fix, not a verified working build. Do not claim the game reaches the menu until confirmed.


## 2026-11-24: iOS orientation correction candidate

Further inspection of the previous iPhone log showed the SDL window was actually created as 393x852 (portrait), despite ios/Info.plist declaring LandscapeLeft and LandscapeRight. DXVK then reported and selected 393x852, so the earlier GetAdapterDisplayMode alignment alone could not provide the landscape game mode. SDL 2.30.9's UIKit implementation explicitly reads SDL_HINT_ORIENTATIONS in UIKit_GetSupportedOrientations().

Change: runtime/platform_sdl.c now sets SDL_HINT_ORIENTATIONS to "LandscapeLeft LandscapeRight" on __IPHONEOS__ before SDL_Init. Android and desktop behavior is unchanged. Backup: runtime/platform_sdl.c.bak-ios-orientation-hint-20261124.

Combined candidate IPA (includes the prior iOS GetAdapterDisplayMode SDL-window fix): build/ios/OblivionLauncher-windows-unsigned.ipa
SHA-256: 80651E9B97FFD72C9F92BF730ABB1B1D8BDD316810FFCAF7D94FC4F340FD24CA
Size: 78,914,729 bytes. Build exit code 0; verify_ipa.py passed; git diff --check passed (only existing LF/CRLF warnings).

Not yet tested on-device. Expected diagnostic after installation: platform: window should be landscape (e.g. 852x393 rather than 393x852), and DXVK display mode should follow that orientation. Do not mark the port working until it reaches the main menu and gameplay is verified.


## 2026-11-24: analysis of newly uploaded iPhone logs (log(2).txt)

New uploaded files: log(2).txt (14,465 lines), oblivion-startup.log, oblivion-runtime.log. The latest runtime log confirms game folder import and validation succeeded (Oblivion.exe and Oblivion.esm present); runtime enters game entry. SDL reports actual window 393x852 (portrait). GetAdapterDisplayMode iOS window mode also reports 393x852, so the previous host-vs-SDL display-mode mismatch is no longer present in this run. The orientation candidate did not result in a landscape SDL window in this capture.

MoltenVK 1.4.3 enumerates Apple A18 GPU and creates VkInstance. Direct3DCreate9 returns a valid host object and guest wrapper. There is no CreateDevice call in the log. Crash diagnostics: f_4980D0 returns eax=00a3df00 (low byte 0); B34FC4=04000578; B42160=04000578; B42158=ff000640; B42150=0000102c; B06C54=0; B06C74=1. Then B42154 is still zero at guest PC 0x49871B; signal 10, fault_address=0x7000000000. Therefore the failure remains in the pre-CreateDevice adapter/mode selection path, not file import, Vulkan instance creation, or Direct3DCreate9 object creation.

Source inspection: f_4980D0 checks the selected index B06C54 against the adapter/list object pointed to by B34FC4, then requires a non-null selected entry before returning true. f_498340 branches around f_76BD40 when this check returns false; f_76BD40 is the path that initializes B42154. The current log does not expose the list count/entry pointer contents, so the exact reason f_4980D0 rejects index 0 is not yet proven. Next diagnostic should capture TL32(TL32(B34FC4)) (list count), TL32(TL32(B34FC4)+8) (entry array pointer), TL16(TL32(B34FC4)+0xE), and the selected entry pointer; also log the host IDirect3D9::GetAdapterCount result. Do not assume the remaining cause is orientation until those values are known.

Important correction: the latest log shows GetAdapterDisplayMode and SDL window dimensions agree at 393x852. The prior explanation that the host portrait mode disagreed with SDL's enumerated modes is no longer sufficient to explain the current crash. Do not apply speculative mode-selection bypasses or initialize B42154 unconditionally.


## 2026-11-24: combined orientation enforcement + D3D9 adapter diagnostics candidate

The previous log's 393x852 window is not just a GetAdapterDisplayMode mismatch: SDL's UIKit path computes an orientation mask by intersecting SDL_HINT_ORIENTATIONS with orientations allowed by the app. If the intersection is empty, SDL falls back to the app mask. SetupWindowData swaps width/height only when the final mask excludes portrait. The prior runtime still reported 393x852, so the landscape hint had not produced a landscape-sized SDL window. The plist contains landscape-only UISupportedInterfaceOrientations, but the actual final UIKit mask was not logged yet.

Changes in this candidate:
- runtime/platform_sdl.c now sets SDL_HINT_ORIENTATIONS with SDL_HINT_OVERRIDE before SDL_Init, so lower-priority defaults/environment hints cannot silently supersede the app's landscape request.
- SDL2 SDL_uikitwindow.m logs the hint, app-valid orientation mask, final orientation mask, and requested window dimensions.
- SDL2 SDL_uikitview.m explicitly calls setNeedsUpdateOfSupportedInterfaceOrientations and UIWindowScene requestGeometryUpdateWithPreferences after attaching the SDL root controller. This addresses the iOS 16+ scene geometry request needed to rotate an already active scene. The source backup is SDL_uikitview.m.bak-ios-geometry-20261124.
- D3D9 iOS-only diagnostics now log GetAdapterCount, GetAdapterIdentifier, GetAdapterModeCount, EnumAdapterModes, GetDeviceCaps, CheckDeviceType, CheckDeviceFormat, and adapter-entry construction results. Android/desktop behavior is unchanged; diagnostic LOG calls are guarded by __IPHONEOS__.
- gen/exe_06.c now logs the B34FC4 object layout: adapter count, array pointer, capacity/size/valid fields, first entry, selected index, and f_4980D0 result.

Reason for expanding D3D diagnostics: f_4980D0 is a multi-stage adapter/capability validation function, not simply a null-adapter check. Earlier static/log evidence proves the adapter/mode enumeration path reached GetAdapterDisplayMode and the 0x468 adapter-entry allocation succeeded, but it does not prove which later capability check rejected the candidate. Do not assume GetAdapterCount is zero or bypass f_4980D0. The new logs will isolate the exact failing HRESULT/field.

Latest combined unsigned IPA:
- Path: build/ios/OblivionLauncher-windows-unsigned.ipa
- Size: 78,915,153 bytes
- SHA-256: 13f95d6e9d8507ec7c36a322b3386b72a2abed95a926f0ac1c4dca71113e4cde
- ARM64, bundle com.oblivion.port, version 0.6 (6), minimum iOS 27.0; unsigned for local Impactor signing.
- build-ios-windows.ps1 exit code 0; verify_ipa.py and git diff --check completed without errors (only existing LF/CRLF warnings).

Not device-verified. This is a combined candidate for the next single install/run, not a confirmed working build. On-device results must confirm landscape window dimensions and identify which D3D9 validation call/field rejects the adapter before any final fix is claimed.


## 2026-11-24 follow-up: log(3).txt and combined candidate

- The new device log confirms the selected game copy is readable: `Data`, `Data/Oblivion.esm` (277,504,985 bytes), and `Data/Oblivion - Meshes.bsa` (671,405,897 bytes) all pass stat/open probes. The repeated folder prompt was intentional in `ios/main.m` ("Always show the picker in this recovery build"), not a file-access failure. Changed launcher startup to reuse `NSUserDefaults["LBImportedOblivionPath"]` when the copied game folder still validates; picker is now first-run/recovery only.
- Orientation interpretation correction: `scene.effectiveGeometry.interfaceOrientation=3` is `LandscapeRight`; `UIWindow.bounds=852x393` is already landscape. The stale value is SDL's logical window size, still logged as `393x852`, which then feeds D3D9's display mode. Added a landscape-only clamp in `SDL_uikitviewcontroller.m` so stale portrait-sized `viewDidLayoutSubviews` events cannot revert SDL to portrait, and a sync event in `SDL_uikitview.m` when UIKit's window bounds are landscape but SDL dimensions are portrait.
- Critical diagnostic correction: `ios/RuntimeCore.cmake` defines `LB_IOS`, not `__IPHONEOS__`, for generated game C files. The prior `#if defined(__IPHONEOS__)` guards in `gen/exe_06.c` and `gen/exe_35.c` suppressed the f_4980D0 and adapter-entry diagnostics. Changed those two guards to `LB_IOS`; next device log should now include both markers and expose the actual adapter-list validation result.
- Crash remains unresolved. The log still ends after `f_71B290` returns, with `B42154=0` at guest PC `0x49871B`; do not bypass this null state or call the build playable.
- Combined candidate rebuilt locally on the user's Windows PC with `tools/build-ios-windows.ps1 -Jobs 8`. Exit code 0; IPA size 78,915,113 bytes; SHA-256 `94bae1834d3bf0ae0da68d0a725ea819a96405d2a1d5d71da83441172fd03a42`. Unsigned, bundle `com.oblivion.port`, version 0.6 (6), ARM64, minimum iOS 27.0. `git diff --check` passed (only existing LF/CRLF warnings). This candidate has not yet been installed or validated on-device.


## 2026-11-24 — iOS fallback for null Direct3D9 object at guest PC 0x49871B

- Root fault site dereferences guest global B42154 as an IDirect3D9 COM object and calls vtable slot +0x28 (CheckDeviceFormat). When B42154 is zero, the guest crashes before the method can return.
- Added iOS-only fallback export d3d9_create_guest_fallback() in runtime/d3d9_bridge.cpp. It ensures D3D9 COM vtables are registered, calls host Direct3DCreate9(D3D_SDK_VERSION) on host affinity, and wraps the returned object using d3d9_wrap(IFACE_IDirect3D9).
- Added a guarded check immediately before the 0x49871B dereference in gen/exe_06.c. If B42154 is null, it requests the fallback and stores the valid guest COM handle in B42154; diagnostic output distinguishes installed vs failed fallback. Non-iOS builds are unchanged.
- This is a real Direct3D9 object fallback, not a fake success response. It is intended to let existing CheckDeviceFormat bridge logic execute normally.
- Local Windows-hosted ARM64 iOS build completed successfully (exit 0). IPA: build/ios/OblivionLauncher-windows-unsigned.ipa; size 78,915,193 bytes; SHA-256 92cd3bf9610d16c8bd7a050badfe8a4a4b4926d7b9ffa22275463441190a473d. ZIP test passed; executable contains fallback symbol and diagnostics. Bundle com.oblivion.port, version 0.6 (6), unsigned; sign locally with Impactor.
- Device validation is still pending. This build is a crash-bypass candidate, not a confirmed playable build. On the next run inspect iOS fallback Direct3DCreate9, B42154 fallback installed or B42154 fallback FAILED, then the subsequent CheckDeviceFormat result and next failure location.


## 2026-11-24 — log(4).txt: move D3D9 fallback before adapter initialization

- The device log confirms the late fallback from the previous build worked technically: host Direct3DCreate9 returned 0x10ed69420 and d3d9_wrap produced guest handle 0x20006710. However, it was installed at guest PC 0x49871B, after f_76BD40 had already attempted to initialize the adapter state. The downstream global B350D8 therefore remained null.
- The new crash is not the old B42154 null dereference. It is a null access in f_497E10: its first operation reads guest memory at ecx+0x880, while ecx was loaded from B350D8 and is zero. This exactly explains fault_address=0x7000000880. The call comes from f_498340 at guest return address 0x498D2A.
- Corrected the recovery point in gen/exe_35.c: attempt a real Direct3DCreate9 fallback inside f_761DF0, immediately after the internal factory result is tested, and also on its common failure path. This occurs before f_76BD40 consumes B42154 and before the game tries to initialize B350D8. The existing late guard in gen/exe_06.c remains as a final safety net. All new logic is LB_IOS-only; no fake success HRESULT is introduced.
- Rebuilt locally on the user's Windows PC with tools/build-ios-windows.ps1 -Jobs 8. Exit code 0; IPA size 78,915,193 bytes; SHA-256 63b17a5d41461996c85b8580907f5c14534f02f94bd33de48a9a77ca9a3ba561. ZIP test passed; executable contains early-fallback, failure-path-fallback, and late-fallback diagnostics. Bundle com.oblivion.port, version 0.6 (6), ARM64, minimum iOS 27.0; unsigned for local Impactor signing.
- Device validation pending. Do not describe as playable until it reaches the main menu and gameplay is verified. Orientation is still not fixed in log(4): UIKit bounds are landscape (852x393), but SDL reports platform window 393x852.


## 2026-11-24 follow-up: log(5), orientation root cause, candidate build

- Reviewed uploaded `log(5).txt` (1,981,523 bytes). It still ends at guest fault `0x7000000880`; register state shows `ecx=0`. The previous late fallback installs `B42154=20006710` at guest PC `49871B`, after the earlier initialization path.
- Important provenance finding: this log does **not** contain `IOS_DIAG f_76BD40 enter`, `IOS_DIAG f_761DF0 enter`, or `IOS_DIAG B42154 before f_76BD40`. All three markers are present in the currently built executable. Therefore log(5) does not demonstrate execution of the candidate binary containing the early fallback; do not use it to conclude that the early fallback failed. Future log validation should check these markers first.
- Static trace: `f_498340` calls `f_76BD40`; `f_76BD40` calls `f_761DF0`, then allocates/initializes the 0xB00 graphics wrapper and calls `f_76A1C0`. The caller stores the returned `esi` into `B350D8`; if the wrapper initialization path returns zero, subsequent `f_497E10` dereferences `B350D8+0x880` and faults at `0x7000000880`. This narrows the next graphics investigation to the result of `f_76A1C0` / wrapper construction, but the candidate's device-side trace is still needed before attributing failure to that stage.
- Orientation root cause found in `runtime/platform_sdl.c`: iOS used `SDL_GetDesktopDisplayMode()` dimensions directly. On the test device the display mode was portrait (393x852), so SDL created its fullscreen window portrait even though UIKit later laid out the view landscape (852x393). The later UIKit rotation did not correct SDL's logical window size.
- Fixed iOS initialization to swap width/height when the desktop mode is portrait, before `SDL_CreateWindow`. Android behavior is unchanged. This directly addresses the observed mismatch at creation time.
- Rebuilt with the local Windows build script. Exit code 0. IPA: `build/ios/OblivionLauncher-windows-unsigned.ipa`; 78,915,193 bytes; SHA-256 `67d35fe20768d929e8253e9a0dcde0133aa1ff813b12cc1f68c8283d479f4609`. ZIP test passed; executable contains the early-fallback and f_76BD40 diagnostic markers. Unsigned, sign locally with Impactor.
- This is a candidate build, not yet device-verified or confirmed playable. Next device log should first show SDL `platform: window 852x393` and the `f_76BD40/f_761DF0` diagnostics; then inspect whether `f_76A1C0` returns success and whether `B350D8` becomes nonzero.


## 2026-11-24 log(6) analysis and instrumented candidate

- log(6) confirms orientation fix: UIKit and SDL both report landscape 852x393; runtime prints `platform: window 852x393 (actual SDL window)`. The portrait mismatch is resolved.
- Crash is unchanged: signal 10, fault address `0x7000000880`; guest registers include `ecx=00000000`; backtrace is `f_498340 +16056` (guest return PC `0x498D2A`). The late Direct3D9 fallback still installs `B42154=20006710` at guest PC `0x49871B`, followed by writing RendererInfo.txt and then the null-base dereference.
- Exact log search across all 14,723 lines finds zero occurrences of `IOS_DIAG f_761DF0`, `IOS_DIAG f_76BD40`, and the before/after-callsite markers. However, source control flow in `f_498340` calls `f_76BD40` at guest PC `0x49851E`; `f_76BD40` unconditionally calls `f_761DF0`. Therefore log(6) cannot be used to infer what those functions returned: the installed executable did not contain/run the current diagnostic instrumentation, despite showing the orientation patch.
- Source trace: `f_76BD40` calls `f_761DF0`; on success allocates a 0xB00 wrapper, calls `f_769BE0`, then `f_76A1C0`; a false check sets `esi=0`, and `f_76BD40` returns zero. Caller then leaves `B350D8` null, leading to later `f_497E10` dereference at base+0x880. This is the immediate failure chain to instrument; do not add a null-pointer bypass.
- Fixed a diagnostic blind spot: previous `f_76BD40 after-check` print was guarded by `esi < 0x01000000`, which suppresses output for normal guest object addresses such as 0x60xxxxxx. It now prints unconditionally and safely reports vtable=0 if object is null. Added `f_76BD40 exit result`.
- Rebuilt locally on the Windows PC, exit code 0 (11.64s). Candidate IPA ZIP test passed. Size 78,915,193 bytes; SHA-256 `cd5014ebc3b2a0da9c25efca4445a1601487a8e5cc36d0ea3a05a018d0752960`. Verified executable contains all markers: `IOS_DIAG f_761DF0 enter`, `IOS_DIAG f_76BD40 enter`, `IOS_DIAG f_76BD40 after-check`, `IOS_DIAG f_76BD40 exit result`, `IOS_DIAG B42154 before/after f_76BD40`, and `platform: window`.
- This build is specifically an instrumented diagnostic candidate, not yet a gameplay fix. Do not call it playable. Its purpose is to make the next run identify whether D3D9 factory acquisition, wrapper creation, or `f_76A1C0` validation fails.
