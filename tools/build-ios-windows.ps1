[CmdletBinding()]
param(
  [string]$BuildDir = "",
  [int]$Jobs = 8,
  [switch]$ConfigureOnly,
  [switch]$NoPackage,
  [switch]$ForcePackage,
  [ValidateSet("DXVK", "DXMT")][string]$D3D9Backend = "DXVK",
  [string]$BuildNumber = ""
)
$ErrorActionPreference = "Stop"
$Root = (Resolve-Path (Join-Path $PSScriptRoot "..")).Path
Set-Location $Root
if (![string]::IsNullOrWhiteSpace($BuildNumber)) {
  if ($BuildNumber -notmatch '^\d+$') { throw "BuildNumber must be a positive numeric CFBundleVersion: $BuildNumber" }
  $SourcePlist = Join-Path $Root "ios/Info.plist"
  $SourcePlistText = Get-Content -Raw $SourcePlist
  $VersionPattern = '(?s)(<key>CFBundleVersion</key>\s*<string>)([^<]+)(</string>)'
  $VersionMatches = [regex]::Matches($SourcePlistText, $VersionPattern)
  if ($VersionMatches.Count -ne 1) { throw "Expected exactly one CFBundleVersion in $SourcePlist" }
  if ($VersionMatches[0].Groups[2].Value -ne $BuildNumber) {
    $BackupDir = Join-Path $Root ("task/backup_build_metadata_" + (Get-Date -Format "yyyyMMdd_HHmmss"))
    New-Item -ItemType Directory -Force $BackupDir | Out-Null
    Copy-Item $SourcePlist (Join-Path $BackupDir "Info.plist.before")
    $SourcePlistText = [regex]::Replace($SourcePlistText, $VersionPattern, [System.Text.RegularExpressions.MatchEvaluator]{ param($m) $m.Groups[1].Value + $BuildNumber + $m.Groups[3].Value }, 1)
    [System.IO.File]::WriteAllText($SourcePlist, $SourcePlistText, [System.Text.UTF8Encoding]::new($true))
    Write-Host "Updated CFBundleVersion to $BuildNumber (backup: $BackupDir)" -ForegroundColor Yellow
  }
}
if ([string]::IsNullOrWhiteSpace($BuildDir)) {
  $BuildDir = if ($D3D9Backend -eq "DXMT") { "build/ios-windows-dxmt" } else { "build/ios-windows" }
}
$Sdk = if ($env:NXW_IOS_SDK) { $env:NXW_IOS_SDK } else { "D:\NXNativeWindows\sdk\iPhoneOS.sdk" }
$Llvm = if ($env:NXW_LLVM_BIN) { $env:NXW_LLVM_BIN } else { "C:\msys64\ucrt64\bin" }
$Cmake = (Get-Command cmake -ErrorAction Stop).Source
Get-Command ninja -ErrorAction Stop | Out-Null
$Python = (Get-Command python -ErrorAction Stop).Source
$Toolchain = Join-Path $Root "cmake/ios-windows-toolchain.cmake"
$BuildPath = [IO.Path]::GetFullPath((Join-Path $Root $BuildDir))
foreach ($f in @($Sdk, (Join-Path $Llvm "clang.exe"), (Join-Path $Llvm "clang++.exe"), (Join-Path $Llvm "ld64.lld.exe"), $Toolchain)) {
  if (!(Test-Path $f)) { throw "Missing iOS build component: $f" }
}

$DxmtLibrary = ""
if ($D3D9Backend -eq "DXMT") {
  Write-Host "Building native DXMT D3D9 -> Metal dependency on Windows (no Mac/CI)..." -ForegroundColor Cyan
  & (Join-Path $Root "tools/build-dxmt-ios-windows.ps1") -Jobs $Jobs
  if ($LASTEXITCODE -ne 0) { throw "DXMT Windows cross-build failed: $LASTEXITCODE" }
  $DxmtLibrary = Join-Path $Root "build/dxmt-ios-windows/libdxmt_combined.a"
  if (!(Test-Path $DxmtLibrary)) { throw "Missing DXMT archive: $DxmtLibrary" }
} else {
  $Mvk = Join-Path $Root "third_party/MoltenVK/Package/Release/MoltenVK/static/MoltenVK.xcframework/ios-arm64/libMoltenVK.a"
  if (!(Test-Path $Mvk)) { throw "Missing prebuilt MoltenVK iOS ARM64 archive: $Mvk" }
}

Write-Host "Windows-hosted iOS build: backend=$D3D9Backend; SDK=$Sdk; LLVM=$Llvm; target=arm64-apple-ios27.0; stubs=OFF"
$DxmtFlag = if ($D3D9Backend -eq "DXMT") { "ON" } else { "OFF" }
$CmakeArgs = @(
  '-S', (Join-Path $Root "ios"),
  '-B', $BuildPath,
  '-G', 'Ninja',
  "-DCMAKE_TOOLCHAIN_FILE=$Toolchain",
  "-DNXW_IOS_SDK=$Sdk",
  "-DNXW_LLVM_BIN=$Llvm",
  "-DOBLIVION_IOS_CI_STUBS=OFF",
  "-DLB_D3D9_BACKEND_DXMT=$DxmtFlag",
  "-DLB_D3D9_BACKEND_METAL=OFF",
  "-DDXMT_LIBRARY=$DxmtLibrary"
)
& $Cmake @CmakeArgs
if ($LASTEXITCODE -ne 0) { throw "CMake configure failed: $LASTEXITCODE" }
if ($ConfigureOnly) { return }

& $Cmake --build $BuildPath --target OblivionLauncher --config Release --parallel $Jobs
if ($LASTEXITCODE -ne 0) { throw "iOS ARM64 build failed: $LASTEXITCODE" }
$App = Join-Path $BuildPath "OblivionLauncher.app"
if (!(Test-Path (Join-Path $App "OblivionLauncher"))) { throw "Missing app executable: $App" }
if ($NoPackage) { Write-Host "App bundle built: $App"; return }

if ([string]::IsNullOrWhiteSpace($BuildNumber)) {
  $PlistText = Get-Content -Raw (Join-Path $App "Info.plist")
  $BuildMatch = [regex]::Match($PlistText, '(?s)<key>CFBundleVersion</key>\s*<string>([^<]+)</string>')
  if (!$BuildMatch.Success) { throw "Cannot read CFBundleVersion from $App/Info.plist" }
  $BuildNumber = $BuildMatch.Groups[1].Value.Trim()
}
$BackendTag = if ($D3D9Backend -eq "DXMT") { "dxmt-metal" } else { "dxvk-moltenvk" }
$Dist = Join-Path $Root "dist"
New-Item -ItemType Directory -Force $Dist | Out-Null
$Out = Join-Path $Dist "Oblivios-0.6-$BuildNumber-$BackendTag-unsigned.ipa"
if ((Test-Path $Out) -and !$ForcePackage) { throw "Refusing to overwrite existing rollback/build artifact: $Out (use -ForcePackage only if intentional)" }
& $Python (Join-Path $Root "tools/package_ios_ipa.py") --app $App --output $Out --minimum-ios 27.0 --bundle-id com.oblivion.port --version 0.6 --build $BuildNumber
if ($LASTEXITCODE -ne 0) { throw "IPA packaging failed: $LASTEXITCODE" }
Write-Host "Unsigned IPA created: $Out" -ForegroundColor Green
