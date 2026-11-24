[CmdletBinding()]
param(
    [int]$DurationMinutes = 0,
    [switch]$AllProcesses
)

$ErrorActionPreference = 'Stop'
$ProjectRoot = Split-Path -Parent $PSScriptRoot
$Bin = Join-Path $PSScriptRoot 'libimobiledevice'
$LogsRoot = Join-Path $ProjectRoot 'logs'

$IdTool = Join-Path $Bin 'idevice_id.exe'
$InfoTool = Join-Path $Bin 'ideviceinfo.exe'
$SyslogTool = Join-Path $Bin 'idevicesyslog.exe'
$CrashTool = Join-Path $Bin 'idevicecrashreport.exe'

foreach ($tool in @($IdTool, $InfoTool, $SyslogTool, $CrashTool)) {
    if (-not (Test-Path $tool)) { throw "Missing tool: $tool" }
}

$deviceIds = @(& $IdTool -l)
if ($LASTEXITCODE -ne 0 -or $deviceIds.Count -eq 0) {
    throw 'No paired iPhone found. Unlock it, connect USB, and confirm Trust on the device if prompted.'
}
$udid = ([string]$deviceIds[0]).Trim()
if (-not $udid) { throw 'The device identifier was empty.' }

$stamp = Get-Date -Format 'yyyyMMdd-HHmmss'
$SessionDir = Join-Path $LogsRoot "iphone-session-$stamp"
$CrashDir = Join-Path $SessionDir 'crashreports'
New-Item -ItemType Directory -Force -Path $CrashDir | Out-Null

$deviceName = (& $InfoTool -u $udid -k DeviceName 2>$null | Select-Object -First 1)
$productVersion = (& $InfoTool -u $udid -k ProductVersion 2>$null | Select-Object -First 1)
$productType = (& $InfoTool -u $udid -k ProductType 2>$null | Select-Object -First 1)

@(
    "Captured: $(Get-Date -Format o)"
    "Device: $deviceName"
    "iOS: $productVersion"
    "Product type: $productType"
    "UDID: [redacted]"
    "All processes: $([bool]$AllProcesses)"
) | Set-Content -Path (Join-Path $SessionDir 'session-info.txt') -Encoding UTF8

Write-Host "Session folder: $SessionDir"
Write-Host "Device: $deviceName | iOS $productVersion | $productType"
Write-Host 'Copying crash reports without deleting them from the iPhone...'
& $CrashTool -u $udid -e -k $CrashDir -f OblivionLauncher 2>&1 |
    Tee-Object -FilePath (Join-Path $SessionDir 'crash-copy.txt')
if ($LASTEXITCODE -ne 0) {
    Write-Warning "Crash report copy returned exit code $LASTEXITCODE."
}

$SyslogPath = Join-Path $SessionDir 'device-syslog.log'
$syslogArgs = @('-u', $udid, '--no-colors', '-x', '-o', $SyslogPath)
if (-not $AllProcesses) {
    $syslogArgs += @('-p', 'OblivionLauncher')
}

Write-Host "Starting live system log: $SyslogPath"
if ($AllProcesses) {
    Write-Host 'Mode: all processes (large log volume).'
} else {
    Write-Host 'Mode: OblivionLauncher process only. Use -AllProcesses for full device logs.'
}
Write-Host 'Press Ctrl+C to stop capture. Crash reports will be copied again on exit.'

$syslogProcess = $null
try {
    if ($DurationMinutes -gt 0) {
        $argumentLine = ($syslogArgs | ForEach-Object {
            if ($_ -match '\s') { '"' + ($_ -replace '"', '\"') + '"' } else { $_ }
        }) -join ' '
        $syslogProcess = Start-Process -FilePath $SyslogTool -ArgumentList $argumentLine -PassThru -NoNewWindow
        Wait-Process -Id $syslogProcess.Id -Timeout ($DurationMinutes * 60) -ErrorAction SilentlyContinue
        if (-not $syslogProcess.HasExited) {
            Stop-Process -Id $syslogProcess.Id -Force
        }
    } else {
        & $SyslogTool @syslogArgs
    }
} finally {
    if ($syslogProcess -and -not $syslogProcess.HasExited) {
        Stop-Process -Id $syslogProcess.Id -Force -ErrorAction SilentlyContinue
    }
    Write-Host 'Copying newly created crash reports...'
    & $CrashTool -u $udid -e -k $CrashDir -f OblivionLauncher 2>&1 |
        Tee-Object -FilePath (Join-Path $SessionDir 'crash-copy-final.txt')
    Write-Host "Session saved in: $SessionDir"
}
