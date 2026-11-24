param([string]$BuildDir="build/ios-windows",[int]$Jobs=8,[switch]$ConfigureOnly,[switch]$NoPackage)
$ErrorActionPreference="Stop"
$Root=(Resolve-Path (Join-Path $PSScriptRoot "..")).Path
Set-Location $Root
$Sdk=if($env:NXW_IOS_SDK){$env:NXW_IOS_SDK}else{"D:\NXNativeWindows\sdk\iPhoneOS.sdk"}
$Llvm=if($env:NXW_LLVM_BIN){$env:NXW_LLVM_BIN}else{"C:\msys64\ucrt64\bin"}
$Cmake=(Get-Command cmake -ErrorAction Stop).Source
Get-Command ninja -ErrorAction Stop | Out-Null
$Python=(Get-Command python -ErrorAction Stop).Source
$Toolchain=Join-Path $Root "cmake/ios-windows-toolchain.cmake"
$BuildPath=[IO.Path]::GetFullPath((Join-Path $Root $BuildDir))
foreach($f in @($Sdk,(Join-Path $Llvm "clang.exe"),(Join-Path $Llvm "clang++.exe"),(Join-Path $Llvm "ld64.lld.exe"),$Toolchain)){if(!(Test-Path $f)){throw "Missing iOS build component: $f"}}
$Mvk=Join-Path $Root "third_party/MoltenVK/Package/Release/MoltenVK/static/MoltenVK.xcframework/ios-arm64/libMoltenVK.a"
if(!(Test-Path $Mvk)){throw "Missing prebuilt MoltenVK iOS ARM64 archive: $Mvk"}
Write-Host "Windows-hosted iOS build: SDK=$Sdk; LLVM=$Llvm; target=arm64-apple-ios27.0; stubs=OFF"
& $Cmake -S (Join-Path $Root "ios") -B $BuildPath -G Ninja "-DCMAKE_TOOLCHAIN_FILE=$Toolchain" "-DNXW_IOS_SDK=$Sdk" "-DNXW_LLVM_BIN=$Llvm" "-DOBLIVION_IOS_CI_STUBS=OFF"
if($LASTEXITCODE -ne 0){throw "CMake configure failed: $LASTEXITCODE"}
if($ConfigureOnly){return}
& $Cmake --build $BuildPath --target OblivionLauncher --config Release --parallel $Jobs
if($LASTEXITCODE -ne 0){throw "iOS ARM64 build failed: $LASTEXITCODE"}
$App=Join-Path $BuildPath "OblivionLauncher.app"
if(!(Test-Path (Join-Path $App "OblivionLauncher"))){throw "Missing app executable: $App"}
if($NoPackage){Write-Host "App bundle built: $App";return}
$Out=Join-Path $Root "build/ios/OblivionLauncher-windows-unsigned.ipa"
& $Python (Join-Path $Root "tools/package_ios_ipa.py") --app $App --output $Out --minimum-ios 27.0 --bundle-id com.oblivion.port --version 0.6 --build 6
if($LASTEXITCODE -ne 0){throw "IPA packaging failed: $LASTEXITCODE"}
Write-Host "Unsigned IPA created: $Out"
