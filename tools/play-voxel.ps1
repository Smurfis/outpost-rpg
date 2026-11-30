param(
    [ValidateSet("City","Rpg","Settlement","Forest","Caves","Natural","Editable","Lab")]
    [string]$World = "City",
    [ValidateSet("Vulkan","OpenGL")]
    [string]$Renderer = "Vulkan",
    [string]$Godot = $env:GODOT_EXE,
    [switch]$Touch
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
}
$method = if ($Renderer -eq "Vulkan") { "mobile" } else { "gl_compatibility" }
$driver = if ($Renderer -eq "Vulkan") { "vulkan" } else { "opengl3" }
if ($Touch) {
    if ($World -notin @("City","Rpg")) { throw "Touch controls are available in the City and Rpg integration worlds." }
    & $Godot --path $root --rendering-method $method --rendering-driver $driver "res://scenes/$($scenes[$World]).tscn" -- --native-touch
} else {
    & $Godot --path $root --rendering-method $method --rendering-driver $driver "res://scenes/$($scenes[$World]).tscn"
}
