# Oblivios — Known Issues and Future Work

This list records observed or explicitly unverified issues. It separates confirmed project status from hypotheses; do not mark an item fixed without a reproducible device test.

## Priority 0 — verify the current baseline

- [ ] **Test Build 36 on a physical iPhone.** Windows compilation, IPA integrity, and ARM64 checks passed, but the Build 36 runtime has not yet been verified on-device.
- [ ] **Recover and confirm sound.** Build 32 had working graphics but missing sound. Build 36 adds guards for invalid DirectSound 3D coordinates and non-finite mixer samples; audio is still not confirmed fixed.
- [ ] **Keep the Build 32 graphics path stable.** Builds 33–35 were reported to show a white screen. Do not reintroduce their renderer/lifecycle/texture experiments without a separate rollback and device validation.

## Priority 1 — runtime correctness and compatibility

- [ ] **DirectSound / COM coverage.** Earlier logs contained many CoCreateInstance -> E_NOINTERFACE failures. Identify the exact CLSID/IID pairs and implement only interfaces required by observed game calls; avoid generic fake success stubs.
- [ ] **Missing imports and unimplemented runtime calls.** Audit port/log.txt, unresolved imports, and rt_unimpl traps from a fresh device run. Fix the specific high-impact call sites and add regression tests.
- [ ] **Crash/stability investigation.** Capture reproducible crash logs and distinguish guest fail-fast, host exceptions, invalid memory, and lifecycle/device-loss failures. Do not treat static checks as runtime proof.
- [ ] **Save/data path validation.** Verify save enumeration, create/write/rename/delete, and path mapping across the launcher's selected game folder and the app's Documents sandbox. Test with disposable saves and preserve user data.
- [ ] **Game-version compatibility.** Document and test the supported original PC executable variants (upstream reports 1.2.0.416); detect unsupported executable layouts clearly rather than silently proceeding.

## Priority 2 — launcher, controls, and device behavior

- [ ] **Launcher settings.** Ensure all exposed startup settings are applied before the game initializes, persisted, and read from the same configuration path. Prefer actual supported resolutions over percentage-only scaling.
- [ ] **Touch controls.** Tune layout, labels, hit areas, opacity, and movement/look sensitivity on-device; verify gestures do not interfere with UI taps.
- [ ] **Background/foreground lifecycle.** Test suspend/resume and scene resign/activate on a real device. Ensure no GPU work is submitted while iOS disallows background execution, and verify swapchain recovery after returning to the app.
- [ ] **Performance, memory, and thermal behavior.** Collect 20–30 minute gameplay telemetry on-device. Establish a baseline for frame pacing, memory growth, thermal throttling, and resource release before claiming leak or optimization fixes.
- [ ] **Audio completeness.** Once output works, check dialogue, menu, music, ambient world audio, positional attenuation/panning, pause/resume, and long-session buffer cleanup separately.

## Priority 3 — experimental backend and release engineering

- [ ] **DXMT / D3D9-to-Metal.** Keep experimental and disabled in stable builds until the integration builds reproducibly and passes scene, shader, texture, lifecycle, and extended gameplay tests. DXVK + MoltenVK remains the rollback path.
- [ ] **Signing/install workflow.** Document signing and sideloading for the unsigned IPA; verify a clean install and upgrade without deleting saves.
- [ ] **Licensing.** Add a project-wide license only after reviewing ownership and all third-party license obligations. Keep upstream and third-party notices intact.
- [ ] **Release automation.** Make release notes, IPA checksum, package verification, and device-test status part of each release checklist.

## Upstream source

The iOS work is based on the original Android static-recompilation project by **ttom795**:

- Repository: https://github.com/ttom795/Oblivion_Android
- Upstream README describes a static recompilation of the original 2006 PC game for Android and requires the user's own game files.

Oblivios is an independent iOS adaptation; this link identifies the upstream technical source, not an endorsement or a claim that the upstream Android build is an iOS release.
