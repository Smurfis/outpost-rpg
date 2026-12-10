param(
    [Parameter(Mandatory=$true)][string]$Adb,
    [Parameter(Mandatory=$true)][ValidatePattern('^[A-Za-z0-9_.:-]+$')][string]$Serial,
    [Parameter(Mandatory=$true)][ValidatePattern('^[A-Za-z0-9_]+(\.[A-Za-z0-9_]+)+$')][string]$Package,
    [string]$Apk,
    [string]$Repo = (Split-Path -Parent $PSScriptRoot)
)
# Read-only collection. Never install/uninstall/clear data, force stop,
# launch an activity, clear logcat or collect unrelated app logs.
$ErrorActionPreference="Stop"
$Adb=(Resolve-Path $Adb).Path
$Repo=(Resolve-Path $Repo).Path
$out=Join-Path ([System.IO.Path]::GetTempPath()) ("outpost-android-evidence-"+[Guid]::NewGuid().ToString("N"))
New-Item -ItemType Directory -Path $out | Out-Null
function Query-Adb([string[]]$Argv) {
    $output=& $Adb -s $Serial @Argv 2>&1
    if ($LASTEXITCODE -ne 0) { throw "ADB command failed: $($Argv[0])" }
    return ($output | Out-String).Trim()
}
if ((Query-Adb @("get-state")) -ne "device") { throw "Explicitly selected device is not connected/authorized" }
$head=(& git -C $Repo rev-parse HEAD | Out-String).Trim()
if ($LASTEXITCODE -ne 0 -or $head -notmatch '^[0-9a-f]{40}$') { throw "Cannot identify checkout" }
$pkg=Query-Adb @("shell","pm","path",$Package)
if ($pkg -notmatch 'package:') { throw "Selected package is not installed" }
$manifest=[ordered]@{
    checkedUtc=[DateTime]::UtcNow.ToString("o")
    checkoutHead=$head
    package=$Package
    model=(Query-Adb @("shell","getprop","ro.product.model"))
    android=(Query-Adb @("shell","getprop","ro.build.version.release"))
    abi=(Query-Adb @("shell","getprop","ro.product.cpu.abilist"))
    localApkHash=""
    installedApkIdentityVerified=$false
    processAlive=$false
    admittedMarker=$false
    survivalMarker=$false
}
if ($Apk) { $manifest.localApkHash=(Get-FileHash (Resolve-Path $Apk).Path -Algorithm SHA256).Hash }
# Only collect metadata for the specified app, not the full device log.
$packageInfo=Query-Adb @("shell","dumpsys","package",$Package)
($packageInfo -split "\r?\n" | Where-Object { $_ -match '^\s*(versionCode=|versionName=|primaryCpuAbi=|secondaryCpuAbi=)' }) | Out-File -Encoding utf8 (Join-Path $out "package.txt")
try {
    $exitInfo=Query-Adb @("shell","dumpsys","activity","exit-info",$Package)
    $exitInfo | Out-File -Encoding utf8 (Join-Path $out "exit-info.txt")
} catch { "Exit-info unavailable on this device: $_" | Out-File -Encoding utf8 (Join-Path $out "exit-info.txt") }
$pidText=(& $Adb -s $Serial shell pidof $Package 2>$null | Out-String).Trim()
if ($LASTEXITCODE -eq 0 -and $pidText -match '^\d+(\s+\d+)*$') {
    $manifest.processAlive=$true
    foreach ($appPid in ($pidText -split '\s+')) {
        $raw=Query-Adb @("logcat","-d","--pid=$appPid","-v","threadtime","-s","Godot","godot","AndroidRuntime")
        $raw | Out-File -Encoding utf8 (Join-Path $out "app-$appPid.log")
        if ($raw -match 'PHASE6 ADMITTED PLAY \|') { $manifest.admittedMarker=$true }
        if ($raw -match 'PHASE6 ADMITTED PLAY 30 SECONDS \|') { $manifest.survivalMarker=$true }
    }
}
$manifest | ConvertTo-Json -Depth 4 | Out-File -Encoding utf8 (Join-Path $out "manifest.json")
Write-Host "Android evidence: $out"
Write-Host "Process alive=$($manifest.processAlive) admitted=$($manifest.admittedMarker) 30s=$($manifest.survivalMarker)"
Write-Host "Evidence only: no touch, visual, performance, or installed APK identity acceptance is inferred."
