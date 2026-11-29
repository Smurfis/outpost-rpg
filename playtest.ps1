param(
    [string]$GodotPath = '',
    [ValidateSet('OpenGL','VulkanMobile','VulkanForwardPlus')]
    [string]$Renderer = 'OpenGL',
    [ValidatePattern('^[A-Za-z0-9_-]{1,48}$')]
    [string]$SaveSlot = 'default',
    [switch]$RegionBatching,
    [switch]$PackedMesh,
    [switch]$LowCostTerrain,
    [switch]$SectionVisibility,
    [switch]$VertexCompression,
    [switch]$PrintCommand
)
$ErrorActionPreference = 'Stop'
$project = $PSScriptRoot
$godot = Join-Path (Split-Path -Parent $project) 'godot-runtime\Godot_v4.7.2-stable_win64.exe'
if ($GodotPath) { $godot = $GodotPath }
$renderArgs = switch ($Renderer) {
    'OpenGL' { @('--rendering-method','gl_compatibility','--rendering-driver','opengl3') }
    'VulkanMobile' { @('--rendering-method','mobile','--rendering-driver','vulkan') }
    'VulkanForwardPlus' { @('--rendering-method','forward_plus','--rendering-driver','vulkan') }
}
$saveRoot = Join-Path $project '.playtest-saves'
if ($SaveSlot -ne 'default') { $saveRoot = Join-Path (Join-Path $project '.playtest-saves-slots') $SaveSlot }
$launchArgs = @('--path', $project) + $renderArgs + @('res://scenes/main.tscn')
if ($PrintCommand) {
    [pscustomobject]@{ executable = $godot; arguments = $launchArgs; save_root = $saveRoot; requested_renderer = $Renderer; region_batching = [bool]$RegionBatching; packed_mesh = [bool]$PackedMesh; low_cost_terrain = [bool]$LowCostTerrain; section_visibility = [bool]$SectionVisibility; vertex_compression = [bool]$VertexCompression } | ConvertTo-Json -Compress
    return
}
if (-not (Test-Path -LiteralPath $godot -PathType Leaf)) {
    throw "Godot 4.7.2 executable not found: $godot. Supply -GodotPath to use an existing installation."
}
$env:APPDATA = $saveRoot
New-Item -ItemType Directory -Force -Path $env:APPDATA | Out-Null
$env:OUTPOST_GM_MODE = '1'
$env:OUTPOST_CONTINENTAL_WORLD = '1'
$env:OUTPOST_UNDERGROUND_CITY = '1'
$env:OUTPOST_GOBLIN_ENCOUNTERS = '1'
$env:OUTPOST_DISTANT_LOD = '1'
$env:OUTPOST_LOD_VEGETATION = '1'
$env:OUTPOST_LOD_CURTAINS = '1'
$env:OUTPOST_LOD_HAZE = '1'
$env:OUTPOST_LOD_REGIONS = if ($RegionBatching) { '1' } else { '0' }
$env:OUTPOST_PACKED_MESH = if ($PackedMesh) { '1' } else { '0' }
$env:OUTPOST_LOW_COST_TERRAIN = if ($LowCostTerrain) { '1' } else { '0' }
$env:OUTPOST_SECTION_VISIBILITY = if ($SectionVisibility) { '1' } else { '0' }
$env:OUTPOST_VERTEX_COMPRESSION = if ($VertexCompression) { '1' } else { '0' }
$env:OUTPOST_PLAYABLE_WORLD = '0'
Write-Host "Outpost requested renderer: $Renderer (verify actual API with .renderer)"
& $godot @launchArgs
exit $LASTEXITCODE
