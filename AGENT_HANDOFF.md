# Oblivios - Developer Handoff

## Project scope
- This repository is an iOS-only port of the original 2006 PC release of The Elder Scrolls IV: Oblivion.
- Supported target: ARM64 iOS, minimum iOS 27.0.
- Build and packaging are performed locally on Windows with the project's iPhoneOS SDK and LLVM/Clang toolchain. Do not introduce a Mac build host or Mac CI requirement.
- Android APK builds are out of scope. Some Android-named source paths remain because SDL2/DXVK code is shared with the iOS runtime.
- Bundle ID: `com.oblivion.port`; executable: `OblivionLauncher`.

## Graphics baseline
- Build 32 is the last physical-device graphics baseline confirmed by the user.
- Builds 33-35 introduced a white-screen regression. Do not treat those builds as a valid renderer baseline.
- Build 36 restores the Build 32 DXVK + MoltenVK path. DXMT and the standalone Metal D3D9 prototype are experimental and are not enabled in Build 36.
- Do not change swapchain, foreground lifecycle, texture decoding, or renderer code while working on audio unless the user explicitly asks.

## Build 36
- Release tag: `ios-v0.6-build36`.
- Source commit at publication: `6c57adbf7d9a3efbebc989f627b26ee495125758`.
- IPA: `Oblivios-0.6-36-dxvk-moltenvk-unsigned.ipa`.
- SHA-256: `12468a49a0cca2e3946fffad03bc43856c9d33fb0d8dd71275bf2a4b642fee16`.
- Package checks: ZIP CRC and ARM64 Mach-O passed.
- Physical iPhone runtime after the Build 36 audio patch: not yet verified.

## Audio status
- Build 32 graphics worked, but sound was missing.
- Earlier logs showed SDL/CoreAudio DirectSound mixer at 44.1 kHz stereo; several PCM buffers were created, played and reached the mixer.
- Logs also showed invalid listener coordinates near FLT_MAX. Build 36 sanitizes invalid 3D coordinates, uses double precision for spatial math, and zeros non-finite mixer output.
- Audio is not claimed fixed until the user tests Build 36 on iPhone.
- If still silent, inspect a fresh Build 36 log. Investigate audio-session output/peak samples and exact COM CLSID/IID failures. Avoid speculative COM stubs and do not modify graphics.

## Known issues and future work
- The detailed prioritized list is in docs/KNOWN_ISSUES_AND_ROADMAP.md; keep it updated when issues are confirmed or resolved.
- Build 36 still needs physical iPhone verification. Audio is not confirmed fixed.
- Investigate DirectSound/COM E_NOINTERFACE failures by exact CLSID/IID; do not add speculative stubs.
- Audit unresolved imports / rt_unimpl traps and reproduce crashes from fresh device logs.
- Verify save path mapping and full save-file operations inside the app sandbox.
- Validate all launcher startup settings, supported resolution selection, and touch controls on-device.
- Test background/foreground recovery, long-session frame pacing, memory growth, and thermal behavior.
- Keep DXMT experimental and disabled until it passes reproducible build and device gameplay tests.
- Add a project-wide license only after ownership and third-party license review.

## Windows build
Build the next DXVK-based iOS version with a new build number:
```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File tools/build-ios-windows.ps1 -D3D9Backend DXVK -BuildNumber 37 -BuildDir build/ios-windows-oblivios-next -Jobs 8 -NoPackage
```
Package only after verifying the app bundle. IPA files are unsigned by design and should be uploaded as GitHub Release assets, not committed to the source tree.

## Legal and repository hygiene
- Users must provide their own legally obtained game files.
- Never commit game executables, DLLs, BSA/ESM/ESP data, saves, device Documents snapshots, runtime logs, local SDKs, or IDE databases.
- No project-wide license has been assigned. Third-party components retain their own licenses.
- The public README, `docs/RELEASE_NOTES_BUILD36.md`, and `docs/KNOWN_ISSUES_AND_ROADMAP.md` are the current project-facing documentation.
