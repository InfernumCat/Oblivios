# iPhone diagnostics on Windows

The project-local portable tools are in `tools/libimobiledevice/`. They are not added to the machine-wide PATH and are ignored by Git.

## Start a capture

From the project root in PowerShell:

```powershell
powershell -ExecutionPolicy Bypass -File .\tools\collect-iphone-logs.ps1
```

By default the collector records messages from `OblivionLauncher` to keep log volume manageable. Press Ctrl+C to stop. On exit it copies crash reports again.

For a short full-device capture (larger and potentially noisy):

```powershell
powershell -ExecutionPolicy Bypass -File .\tools\collect-iphone-logs.ps1 -AllProcesses -DurationMinutes 2
```

Each run creates a timestamped folder under `logs/iphone-session-*/`. Crash reports are copied with `-keep`; the tool does not delete them from the iPhone. Device identifiers are not written to the session metadata.

## Privacy

Device logs and crash reports can contain personal app names, activity, paths, and identifiers. Keep the `logs/` directory private. It is excluded from Git. Do not upload or share the whole folder; share only the specific OblivionLauncher crash report or log excerpt needed for debugging.

## Tool provenance

The portable Windows x64 archive was downloaded from the GitHub Releases page of `jrjr/libimobiledevice-windows`, release tag `v20261122-74585f8` (2026-11-22). The release tag is shown by GitHub as signed/verified. The downloaded ZIP SHA-256 was:

`82D9802532C28FBDF9E5E0374B2A95348C85569E65DC4023852706B21A8385BC`

The extracted executables are not Authenticode-signed. They remain local to this project and were not installed system-wide.

## Existing OblivionLauncher crash reports found on the connected iPhone

The initial non-destructive device copy contained four reports for this app:

- Three reports from 2026-11-23, app version 0.1 build 1: `EXC_BREAKPOINT / SIGTRAP`. Their main-thread top frame is `___UIApplicationEvaluateRuntimeIssueForNoSceneLifecycleAdoption_block_invoke`, which points to a UIKit scene-lifecycle adoption problem in that older build.
- One report from 2026-11-24 05:12 local time, app version 0.4 build 4: `EXC_BAD_ACCESS / SIGBUS`, `KERN_PROTECTION_FAILURE` at `0x0000007000000000`. Its main-thread stack enters the app's runtime through `rt_call -> lb_runtime_main -> ios_launcher_main -> SDLUIKitDelegate postFinishLaunch`.

These are two distinct crash signatures and must not be treated as one bug. The 0.4 report needs symbolication against the exact matching arm64 binary/dSYM before assigning the fault to a specific source function. The report alone does not prove the logging code caused the crash.

## Current retrieval boundary (2026-11-24)

The collector captures device syslog and copies OblivionLauncher crash reports. It does **not** export the app's private Documents file `Oblivion/Save/log.txt`. The latest fresh runtime log was provided directly by the user. Do not claim this script fetched that file.

The app Documents log and device syslog/crash reports are separate sources. Verify file modification/capture times and app version/build before associating any log with a reproduction. Local logs timestamped 10:50–10:51 are not the run from the IPA installed around 11:07.


## Next diagnostic capture — 2026-11-24

The current local diagnostic IPA writes IOS_DIAG records from f_769BE0, f_76BD40, and f_71B290 into the app runtime log. After the user installs/signs this IPA locally and reproduces the crash, capture the newly updated Documents/Oblivion/Save/log.txt from the current app container (not a cached copy). Preserve the complete IOS_DIAG lines and the full IOS CRASH DIAGNOSTICS block, especially HOST ARM64 pc and GUEST CPU. System syslog/crash reports alone are insufficient for this targeted guest-object investigation.


## Unconditional f_71B290 trace — 2026-11-24

The latest diagnostic IPA emits unconditional IOS_DIAG records around the caller/callee transition:
- IOS_DIAG CALLER before f_71B290
- IOS_DIAG ENTER f_71B290
- IOS_DIAG DEREF f_71B290
- IOS_DIAG CALLER after f_71B290

The runtime opens <Documents>/Oblivion/Save/log.txt by freopen(stderr) in runtime/main.c. The launcher initially opens oblivion-runtime.log, but runtime/main.c replaces stderr with Save/log.txt before guest execution. Thus inspect the fresh Save/log.txt for these markers after a reproduction. Preserve the full crash block and HOST ARM64 pc. If the caller-before marker is absent, confirm the newly rebuilt IPA was installed before drawing conclusions.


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


## Android parity audit — 2026-11-24

Перед добавлением новых диагностических маркеров сверяться с `ANDROID_IOS_RUNTIME_PARITY_AUDIT.md`. Отсутствие `f_76BD40` в текущем логе объясняется явной веткой `f_498340` после `f_4980D0`, которая обходит этот вызов; это не доказательство сбоя dispatch. Системная причина нулевого `B42154` ещё не установлена. Не выпускать очередной diagnostic IPA без нового статического вывода.


## Upstream parity reference — 2026-11-24

Сверять iOS не с локальным Android target, а с https://github.com/ttom795/Oblivion_Android tag 0.2.2. `rt_call/rt_call_ic` совпадают с upstream; отсутствие `f_76BD40` объясняется branch после `f_4980D0`. Следующий объект — return `f_763DE0` / состояние `B42160`, а не новые per-function маркеры. Подробности в `ANDROID_IOS_RUNTIME_PARITY_AUDIT.md`.
