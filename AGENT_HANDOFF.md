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
- Original Build 36 IPA: `dist/Oblivios-0.6-36-dxvk-moltenvk-unsigned.ipa`.
- Original IPA SHA-256: `12468a49a0cca2e3946fffad03bc43856c9d33fb0d8dd71275bf2a4b642fee16`.
- A local repackage with the new original app icon is available as `dist/Oblivios-0.6-36-dxvk-moltenvk-original-icon-unsigned.ipa`.
- Re-iconed IPA SHA-256: `273ea5612ba1a909e5b6d62448a7f849897978ead20434e58fd9f7f18b36758d` (79,548,380 bytes).
- Re-iconed package was made by extracting Build 36 and replacing only the app icon assets; ZIP integrity and ARM64 iOS Mach-O checks passed. No source rebuild or gameplay changes were made.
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

## Legal and repository hygiene (2026-12-02 update)
- The upstream `ttom795/Oblivion_Android` README says not to redistribute anything produced from the game or game files. The repository contains game-derived/static-recompilation material; do not treat it as freely redistributable.
- GitHub metadata confirms `InfernumCat/Oblivios` is currently **Public**. Local legal/icon commits have NOT been pushed. Before force-pushing the cleaned history, the owner must change the repository to Private in GitHub Settings; available connector actions cannot change visibility. Keep it private until upstream and game-rights permissions are clarified.
- No project-wide open-source license can be assigned yet. `LICENSE.md` is a rights notice, not an open-source license. Do not add blanket MIT/GPL/Apache to game-derived or upstream code.
- Original app icon replaced with an abstract portal design. The old Oblivion-derived app icon has been removed from all reachable history of the current local branch; the icon path history now contains only commit `160002c`. Root cover/icon reference files and local icon backup copies were removed.
- New icon assets have no separate reuse license; copyright is reserved by the project maintainer. The project name `Oblivios` remains a trademark risk and needs permission or a distinct name before public distribution.
- Added `THIRD_PARTY_NOTICES.md` and the DXVK zlib license text. SDL2 and MoltenVK license texts remain in their dependency directories/submodule.
- Local licensing/icon commits: `380bf64`, `160002c`, `6aabd0a`, followed by this handoff update on `ios-native-metal-experiment`. The local `ios-v0.6-build36` tag should point to the final local source state before pushing; remote branches/tag are not updated yet.
- Never commit game executables, DLLs, BSA/ESM/ESP data, saves, device Documents snapshots, runtime logs, local SDKs, or IDE databases.
- The public README, `docs/LICENSING_AND_ASSETS.md`, `THIRD_PARTY_NOTICES.md`, `docs/RELEASE_NOTES_BUILD36.md`, and `docs/KNOWN_ISSUES_AND_ROADMAP.md` are current project-facing documentation.
