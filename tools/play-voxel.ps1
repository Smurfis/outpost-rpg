param(
    [ValidateSet("City","Rpg","Settlement","Forest","Caves","Natural","Editable","Lab","Water","Outpost")]
    [string]$World = "City",
    [ValidateSet("Vulkan","OpenGL")]
    [string]$Renderer = "Vulkan",
    [string]$Godot = $env:GODOT_EXE,
    [switch]$Touch,
    [switch]$Perf,
    [switch]$NativeGreedy,
    [switch]$LocalCutaway,
    [switch]$DistantLod,
    [switch]$FlowingWater,
    [switch]$NativeHub,
    [switch]$GM,
    [ValidateSet(40,48,64)]
    [int]$ViewDistance = 48,
    [ValidateSet("Default","Off")]
    [string]$TorchShadows = "Default"
)
$ErrorActionPreference = "Stop"
$root = Split-Path -Parent $PSScriptRoot
if (-not $Godot) {
    $Godot = Join-Path (Split-Path -Parent $root) "godot-runtime\Godot_v4.7.2-stable_win64.exe"
}
if (-not (Test-Path -LiteralPath $Godot -PathType Leaf)) {
    throw "Godot not found: $Godot. Pass -Godot with the executable path or set GODOT_EXE."
}
$scenes = @{
    City = "outpost_city_voxel_playtest"
    Rpg = "outpost_rpg_voxel_playtest"
    Settlement = "outpost_settlement_voxel_playtest"
    Forest = "outpost_forest_voxel_playtest"
    Caves = "outpost_cave_voxel_playtest"
    Natural = "outpost_natural_voxel_playtest"
    Editable = "outpost_voxel_playtest"
    Lab = "voxel_tools_lab"
    Water = "outpost_water_voxel_playtest"
    Outpost = "ui/native_outpost_title"
}
$method = if ($Renderer -eq "Vulkan") { "mobile" } else { "gl_compatibility" }
$driver = if ($Renderer -eq "Vulkan") { "vulkan" } else { "opengl3" }
$userArgs = @()
if ($Touch -or $Perf -or $ViewDistance -ne 48 -or $TorchShadows -ne "Default") {
    if ($World -notin @("City","Rpg","Outpost")) { throw "Touch and performance controls are available in City and Rpg integration worlds." }
    if ($Touch) { $userArgs += "--native-touch" }
    if ($Perf) { $userArgs += "--native-perf" }
    $userArgs += "--native-view-distance=$ViewDistance"
    $userArgs += "--native-torch-shadows=$($TorchShadows.ToLowerInvariant())"
}
if ($NativeGreedy) { $userArgs += "--native-greedy" }
if ($LocalCutaway) {
    if ($World -notin @("City","Outpost")) { throw "-LocalCutaway is available only in the City playtest." }
    $userArgs += "--native-local-cutaway"
}
if ($DistantLod) {
    if ($World -notin @("City","Rpg","Outpost")) { throw "-DistantLod is available only in City and Rpg." }
    $userArgs += "--native-distant-lod"
}
if ($FlowingWater) {
    if ($World -notin @("City","Rpg","Outpost")) { throw "-FlowingWater is available in City and Rpg; use -World Water for the separate lab." }
    $userArgs += "--native-water"
}
if ($GM) {
    if ($World -notin @("City","Rpg","Outpost")) { throw "-GM requires City, Rpg or Outpost." }
    $userArgs += "--native-gm"
}
if ($NativeHub) {
    if ($World -notin @("City","Rpg","Outpost")) { throw "-NativeHub requires City or Rpg." }
    $userArgs += "--native-hub"
}
$launchArgs = @("--path",$root,"--rendering-method",$method,"--rendering-driver",$driver)
if ($Perf) {
    $logDirectory = Join-Path $root ".voxel-test-logs"
    New-Item -ItemType Directory -Force -Path $logDirectory | Out-Null
    $log = Join-Path $logDirectory ("perf-" + $Renderer + "-r" + $ViewDistance + "-torch" + $TorchShadows + "-water" + [int]$FlowingWater.IsPresent + "-lod" + [int]$DistantLod.IsPresent + "-localcut" + [int]$LocalCutaway.IsPresent + "-greedy" + [int]$NativeGreedy.IsPresent + "-" + (Get-Date -Format "yyyyMMdd-HHmmss") + ".log")
    Write-Host "Performance log: $log"
    $launchArgs += @("--log-file",$log)
}
$launchArgs += "res://scenes/$($scenes[$World]).tscn"
if ($userArgs.Count -gt 0) { $launchArgs += "--"; $launchArgs += $userArgs }
& $Godot @launchArgs
