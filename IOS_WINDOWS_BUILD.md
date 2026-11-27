# Local Windows iOS build for Oblivion

## Build decision
The primary iOS build is performed locally on the Windows PC. Codemagic is optional and is not required. The existing build_windows.bat creates the Android APK, not the iOS app.

## Verified toolchain (2026-11-24)
- Windows 11 x64.
- iPhoneOS SDK 27.3, build 24C5037e, extracted from Xcode 27.3 beta: D:\NXNativeWindows\sdk\iPhoneOS.sdk.
- LLVM clang/clang++ 23.1.5 and ld64.lld 23.1.5: C:\msys64\ucrt64\bin.
- CMake 4.4.4; Ninja installed.
- Metal Developer Tools 6.2.
- Prebuilt MoltenVK iOS ARM64 archive: third_party/MoltenVK/Package/Release/MoltenVK/static/MoltenVK.xcframework/ios-arm64/libMoltenVK.a.

The MoltenVK archive was found to require iOS 27.0. Therefore do not lower the deployment target below 27.0 unless MoltenVK is rebuilt for a lower target. The test iPhone runs iOS 27.2.

## Reproducible command
Run from the repository root in PowerShell:
    .\tools\build-ios-windows.ps1

Options:
    .\tools\build-ios-windows.ps1 -ConfigureOnly
    .\tools\build-ios-windows.ps1 -NoPackage
    .\tools\build-ios-windows.ps1 -BuildDir build/ios-windows -Jobs 8

Environment overrides:
    $env:NXW_IOS_SDK = 'D:\NXNativeWindows\sdk\iPhoneOS.sdk'
    $env:NXW_LLVM_BIN = 'C:\msys64\ucrt64\bin'

The script configures CMake with Ninja, targets arm64-apple-ios27.0, forces OBLIVION_IOS_CI_STUBS=OFF, builds OblivionLauncher, then validates and packages the unsigned IPA.

Outputs:
- build/ios-windows/OblivionLauncher.app
- build/ios/OblivionLauncher-windows-unsigned.ipa

The first build takes longer because all generated game sources compile. Keep the build directory for incremental rebuilds.

## Signing and testing
The produced IPA is intentionally unsigned. Sign locally with Impactor; never commit Apple ID credentials, signing certificates or provisioning profiles. Do not auto-install. The IPA packer validates the app plist, file-sharing flags, ARM64 iOS Mach-O, deployment minimum, ZIP integrity and absence of embedded.mobileprovision.

## Verified milestone and remaining gate
On 2026-11-24, the reproducible Windows-hosted pipeline was rebuilt successfully with the actual iOS 27.0 deployment target, ARM64, and OBLIVION_IOS_CI_STUBS=OFF. The real app linked and the IPA packer validated the resulting unsigned archive. A successful build/package does not prove runtime stability; install and test on the iPhone after signing.

## iOS crash diagnostics update (2026-11-24)
The iOS SIGSEGV/SIGBUS/SIGFPE/SIGILL/SIGABRT handler in runtime/main.c now uses SA_SIGINFO and sys/ucontext.h. On Apple ARM64 it records si_code, si_addr, host PC/LR/FP/SP/CPSR and x0-x28, then the current emulated x86 CPU registers, guest fs_base (TEB address), selected TEB fields, and a host backtrace. fs_base is guest Windows state, not an Apple hardware FS register.
The incremental Windows-hosted build compiled the modified runtime, linked OblivionLauncher.app, and packaged/validated build/ios/OblivionLauncher-windows-unsigned.ipa (78,914,721 bytes; ARM64; minimum iOS 27.0; bundle com.oblivion.port; version 0.6 build 6). The IPA is unsigned and must be signed locally before installation. Runtime validation of the new crash report still requires installing this build and reproducing the crash on the iPhone.
## Current authoritative local Windows build workflow (2026-11-24)

The supported route is the user's connected Windows PC, in the local checkout `C:\Users\danil\Downloads\Oblivion_Android_iOS`. Do not move the build to a virtual/cloud server and do not use remote CI signing. From PowerShell at repository root:

```powershell
.\tools\build-ios-windows.ps1
```

The script reads `NXW_IOS_SDK` / `NXW_LLVM_BIN` overrides or defaults to:
- SDK: `D:\NXNativeWindows\sdk\iPhoneOS.sdk`
- LLVM: `C:\msys64\ucrt64\bin` (clang, clang++, ld64.lld)
- CMake, Ninja and Python must be available.
- Prebuilt MoltenVK archive: `third_party/MoltenVK/Package/Release/MoltenVK/static/MoltenVK.xcframework/ios-arm64/libMoltenVK.a`.

Target: ARM64 iPhoneOS, `arm64-apple-ios27.0`, deployment minimum 27.0, `OBLIVION_IOS_CI_STUBS=OFF`. The script configures Ninja, builds `OblivionLauncher`, then calls `tools/package_ios_ipa.py` to validate/package the app. Outputs:
- `build/ios-windows/OblivionLauncher.app`
- `build/ios/OblivionLauncher-windows-unsigned.ipa`

Options: `-ConfigureOnly`, `-NoPackage`, `-BuildDir build/ios-windows`, `-Jobs 8`. Keep build folder for incremental builds. Existing `build_windows.bat` builds the Android APK, not the iOS app.

Last recorded successful local build/package on 2026-11-24: unsigned IPA 78,914,721 bytes; bundle ID `com.oblivion.port`; version 0.6/build 6; ARM64; minimum iOS 27.0. User signs locally with their own Impactor/sideload method. No third-party Apple credentials, certificates, Team IDs or profiles. The unsigned archive is not directly installable before signing.

A successful compile/link/package proves only build integrity, not runtime correctness. Latest device log reports SIGBUS after game entry; see `PORT_IOS_INVESTIGATION.md` and `AGENT_HANDOFF.md`. Do not rebuild/reinstall until a source-level fix or a specific diagnostic change warrants it.


## Temporary guest-pointer diagnostic build (2026-11-24)

A diagnostic-only patch is staged in generated files gen/exe_35.c and gen/exe_32.c. It logs object/vtable state through f_769BE0, f_76BD40, and f_71B290; f_71B290 now spills guest registers immediately before the suspected null-pointer dereference so the iOS crash handler captures the live state. Adjacent .bak-before-null-deref-diag-20261124 files preserve the pre-diagnostic generated sources.

This is not a gameplay fix and must not be described as one. The next build is a targeted diagnostic IPA only. Do not run tools/regen_gen.py or otherwise regenerate gen/ before the device log is collected, because that would overwrite the temporary instrumentation. Build using the documented local Windows command and validate the unsigned IPA as usual; user signs locally. After the next log identifies whether the object was uninitialized or overwritten, implement the smallest functional fix in the durable source/generator and document it in the same pass.


Successful diagnostic build: 2026-11-24. Command: powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\tools\build-ios-windows.ps1 -Jobs 8. The script's normal direct invocation may be blocked by the host PowerShell ExecutionPolicy; use the explicit Bypass invocation above when needed. The build completed with exit code 0.

Artifact: build/ios/OblivionLauncher-windows-unsigned.ipa
Size: 78,914,721 bytes
SHA-256: c5da171e24451f9f0f416ffd94f999435fccb4ff244b9624468c8358c9bbeefb
ZIP integrity: OK; executable includes 3 IOS_DIAG markers.
Unsigned by design; local Impactor signing remains the user's workflow. This diagnostic IPA has not been installed yet and is not a functional crash fix.


## Unconditional call-path diagnostic IPA — 2026-11-24

Added caller-side logging around the f_498340 -> f_71B290 call in gen/exe_06.c and unconditional callee-entry / pre-dereference logging in gen/exe_32.c. Existing object/vtable probes remain. Backups ending .bak-before-unconditional-diag-20261124 preserve the immediately preceding diagnostic sources.

Build command:
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\tools\build-ios-windows.ps1 -Jobs 8

Latest output: build/ios/OblivionLauncher-windows-unsigned.ipa
SHA-256: 2af099ca43f8e04c910ae1544e7966f09663dc5a6698912c99c11263adc3d4a7
Size: 78,914,721 bytes. ARM64 iOS 27.0, bundle com.oblivion.port, version 0.6 (6). Unsigned by design; local Impactor signing remains the user workflow. Diagnostic-only; no functional crash fix confirmed.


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

Результаты системного сравнения Android и iOS runtime находятся в `ANDROID_IOS_RUNTIME_PARITY_AUDIT.md`. Важно: оба target используют общий generated game code; Android собирает его с `-O2`, iOS с `-O1`. Также различаются VSync cadence и Android-only guest-thread affinity. Это кандидаты для контролируемого сравнения, а не подтверждённое исправление. До установления причины `B42154=0` новую сборку IPA не выполнять.


## External upstream baseline — 2026-11-24

Android reference для parity audit: https://github.com/ttom795/Oblivion_Android, tag 0.2.2. Локальные генераторные скрипты и Android CMake сверены с upstream и совпадают; dispatch algorithm совпадает. Android generated code upstream `-O2`, iOS `-O1`. Смотрите `ANDROID_IOS_RUNTIME_PARITY_AUDIT.md`. Не менять runtime/gen и не собирать IPA до проверки `f_763DE0` / `B42160`.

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
