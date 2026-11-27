# Native iOS Runtime — implementation plan

## Scope and invariant

The goal is a native iOS host/runtime for the existing Oblivion guest executable. The generated x86 game logic and its guest address-space model remain the compatibility core; they are not blindly rewritten into Objective-C or Swift. Windows-facing host services are migrated behind explicit interfaces, and the graphics backend is ultimately replaced by a Metal implementation.

Android is the known-good reference implementation and must remain unchanged. Existing iOS/MoltenVK work remains available until the native path proves equivalent. No existing runtime path is deleted during bring-up.

## Current architecture (verified in source)

- `ios/CMakeLists.txt` builds a UIKit launcher, SDL2, and links Metal/QuartzCore frameworks.
- `ios/RuntimeCore.cmake` compiles all generated game C sources and shared runtime C/C++ sources into `OblivionRuntimeCore`.
- The current iOS graphics path still compiles the Android DXVK D3D9 implementation as `dxvk_d3d9`, with MoltenVK as the Vulkan implementation.
- `runtime/d3d9_bridge.cpp` marshals guest COM calls to host `IDirect3D9/IDirect3DDevice9` objects; `runtime/d3d9_bridge_gen.cpp` contains generated method thunks.
- `runtime/platform_sdl.c` owns the SDL window and event/input loop.
- `runtime/rt.h` defines the guest memory model and Windows-like runtime ABI.

Therefore, the current iOS target is not a native Metal renderer. Linking the Metal framework alone does not make the DXVK/MoltenVK path native.

## Migration strategy

1. **Metal bring-up (this change):** add an isolated Objective-C++ probe that creates a Metal device, allocates a render target, encodes a clear pass, submits it, and waits for completion. This validates direct Metal access without SDL/Vulkan/DXVK.
2. **Platform services seam:** separate window/surface lifecycle, clocks, files, threads, input, audio, and diagnostics from the guest ABI. Keep the current SDL implementation as the compatibility backend while defining iOS-native implementations incrementally.
3. **D3D9 semantic inventory:** derive the actually used D3D9 interfaces, methods, formats, shaders, render states, resources, and presentation behavior from the guest call sites and Android reference. Do not attempt to implement all of D3D9 spec without evidence.
4. **Metal D3D9 backend:** implement the required subset behind the existing guest COM marshalling boundary (or a narrow backend interface), initially supporting device creation, swapchain, surfaces, buffers, textures, shaders, state, draw, and present. Maintain explicit HRESULT/error propagation and resource lifetime.
5. **Incremental parity:** compare Android and iOS call traces and image/output checkpoints; add methods only when required by observed game paths.
6. **Cutover:** make native Metal the iOS default only after it can pass startup, menu, save-load, and gameplay checks. Keep a build-time rollback to the current DXVK path until then.

## First milestone

`ios/native/LBMetalProbe.mm` is a deliberately isolated direct-Metal smoke test. It is not a renderer and does not claim to run the game. The launcher records whether the offscreen render pass succeeds. It is safe to leave the existing runtime path unchanged.

## Build and verification constraints

- Windows-hosted iOS build uses the local iPhoneOS SDK and LLVM toolchain configured by `tools/build-ios-windows.ps1`.
- The native Metal module is Objective-C++ and requires the same iOS SDK already used by the launcher.
- Every milestone must compile with the local Windows build script. Device verification is required for runtime behavior.
- Never change Android sources as part of the iOS backend migration.


## 2026-11-24 — native Metal bring-up milestone

Created and switched to the isolated branch `ios-native-runtime`; all pre-existing worktree changes were carried forward and no Android source files were modified by this milestone.

### Verified source inventory

- The iOS target currently compiles generated game C plus shared runtime C/C++ into `OblivionRuntimeCore`.
- The iOS graphics path still builds `dxvk_d3d9` and links the MoltenVK static archive. The presence of the Metal framework in the linker list does not mean the game renderer is already native Metal.
- Guest D3D9 marshalling consists of 16 COM interface IDs and 248 generated guest-call wrappers in `runtime/d3d9_bridge_gen.cpp`, plus hand-marshalled calls in `runtime/d3d9_bridge.cpp`.
- The shared runtime references 38 distinct SDL APIs across windowing, input, timing, audio, and synchronization. This is the concrete platform-services migration inventory.

### Implemented first native slice

- Added `ios/native/LBMetalProbe.h/.mm`.
- The probe uses Metal directly (no SDL, Vulkan, MoltenVK, or DXVK calls): create `MTLDevice`, create `MTLCommandQueue`, allocate a 16x16 BGRA8 render target, encode a clear render pass, submit it, and wait for completion.
- The iOS launcher invokes the probe early and writes `NATIVE METAL PROBE PASS/FAIL` to the startup log.
- Added `IOS_NATIVE_RUNTIME_PLAN.md` describing the migration boundary and staged cutover. Existing runtime remains the rollback path.

### Build result

- Windows-hosted ARM64 iOS build succeeded with the configured local iPhoneOS SDK/LLVM toolchain; Objective-C++ Metal source compiled and linked.
- IPA: `build/ios/OblivionLauncher-windows-unsigned.ipa`.
- Current build hash: `68acc7c4755ab6038a624f6b243cbe0fbe844f4a57163fb69baf9300cfcf0850`.
- This confirms compile/link only. The Metal command-buffer pass has not yet been executed on the iPhone; the probe is not the game's D3D9 renderer and the game is not claimed playable.

### Next engineering work

1. Verify the Metal probe once on-device using the exact IPA hash above.
2. Add a native Metal context/layer lifecycle independent of SDL.
3. Capture actual D3D9 method usage from a successful Android run and compare the iOS guest trace; use that evidence to define the minimum Metal-backed D3D9 subset rather than implementing all 248 wrappers speculatively.
4. Move platform services behind narrow interfaces; replace SDL subsystems incrementally without changing guest Win32 semantics.
5. Implement the native D3D9-on-Metal backend and cut over only after menu/gameplay parity.
