param(
    [string]$Adb = "adb",
    [string]$Package = "com.fivestarinteractive.outpost.voxel.native04",
    [string]$Output = (Join-Path $PWD ("Outpost-Crash-" + (Get-Date -Format "yyyyMMdd-HHmmss") + ".txt"))
)
$ErrorActionPreference = "Stop"
if (-not (Get-Command $Adb -ErrorAction SilentlyContinue)) {
    throw "ADB not found. Install Android SDK Platform Tools and pass -Adb with the full adb.exe path."
}
$deviceList = & $Adb devices
if ($LASTEXITCODE -ne 0 -or @($deviceList | Where-Object { $_ -match '\sdevice$' }).Count -ne 1) {
    throw "Connect exactly one unlocked USB-debugging-authorized Android device."
}
# Preserve all existing log buffers. Do not clear app data, uninstall, or
# clear logcat. Collect only this package and system crash/memory evidence.
function Add-Section([string]$Title, [object[]]$Lines) {
    Add-Content -LiteralPath $Output -Encoding UTF8 -Value ("`n=== " + $Title + " ===")
    $Lines | Add-Content -LiteralPath $Output -Encoding UTF8
}
Set-Content -LiteralPath $Output -Encoding UTF8 -Value ("Outpost crash capture " + (Get-Date -Format o) + "`nPackage: " + $Package)
Add-Section "Android and hardware" @(
    & $Adb shell getprop ro.product.model
    & $Adb shell getprop ro.build.version.release
    & $Adb shell getprop ro.product.cpu.abilist
    & $Adb shell getprop ro.hardware
)
Add-Section "Installed app" @(& $Adb shell dumpsys package $Package | Select-String "versionName=|versionCode=|primaryCpuAbi=|targetSdk=")
Add-Section "Recent app process exits (Android 11+)" @(& $Adb shell dumpsys activity exit-info $Package)
Add-Section "Native and Java crash buffer" @(& $Adb logcat -b crash -d -t 500 -v threadtime | Select-String -Pattern ([regex]::Escape($Package)+"|FATAL EXCEPTION|Fatal signal|SIGSEGV|SIGABRT|backtrace|libgodot|libvoxel|Abort message|Outpost") -Context 1,8)
Add-Section "App startup and process termination" @(& $Adb logcat -b main -b system -d -t 12000 -v threadtime | Select-String -Pattern ([regex]::Escape($Package)+"|NATIVE STARTUP|NATIVE WFC|NATIVE LIGHT|lmkd|lowmemorykiller|Out of memory|OutOfMemoryError|Fatal signal|libgodot|libvoxel|EGL_BAD_ALLOC") -Context 0,2)
Add-Section "Memory snapshot after exit" @(& $Adb shell dumpsys meminfo $Package)
Add-Section "Last durable startup checkpoint" @(& $Adb shell run-as $Package cat files/native_startup.txt 2>&1)
Write-Host "Saved crash report: $Output"
Write-Host "Review the report for unrelated personal details before sharing. No files or app state were changed."
