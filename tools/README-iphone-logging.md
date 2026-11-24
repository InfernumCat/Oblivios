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
