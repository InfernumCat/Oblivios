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