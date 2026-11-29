param([string]$GodotPath = '')
$ErrorActionPreference = 'Stop'
$project = $PSScriptRoot
$godot = Join-Path (Split-Path -Parent $project) 'godot-runtime\Godot_v4.7.2-stable_win64.exe'
if ($GodotPath) { $godot = $GodotPath }
if (-not (Test-Path -LiteralPath $godot -PathType Leaf)) {
    throw "Godot 4.7.2 executable not found: $godot. Supply -GodotPath to use an existing installation."
}
$env:APPDATA = Join-Path $project '.playtest-saves'
New-Item -ItemType Directory -Force -Path $env:APPDATA | Out-Null
$env:OUTPOST_GM_MODE = '1'
$env:OUTPOST_CONTINENTAL_WORLD = '1'
$env:OUTPOST_UNDERGROUND_CITY = '1'
$env:OUTPOST_GOBLIN_ENCOUNTERS = '1'
$env:OUTPOST_DISTANT_LOD = '1'
$env:OUTPOST_LOD_VEGETATION = '1'
$env:OUTPOST_LOD_CURTAINS = '1'
$env:OUTPOST_LOD_HAZE = '1'
$env:OUTPOST_PLAYABLE_WORLD = '0'
& $godot --path $project --rendering-method gl_compatibility res://scenes/main.tscn
exit $LASTEXITCODE
