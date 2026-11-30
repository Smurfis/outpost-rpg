param(
    [string]$GodotPath = '',
    [ValidateSet('OpenGL','VulkanMobile','VulkanForwardPlus','Automatic')]
    [string]$Renderer = 'OpenGL',
    [ValidatePattern('^[A-Za-z0-9_-]{1,48}$')]
    [string]$SaveSlot = 'default',
    [ValidateSet('Legacy','Performance','Balanced','Quality','Automatic')]
    [string]$GraphicsProfile = 'Legacy',
    [ValidateSet(30,60,120)]
    [int]$TargetFps = 30,
    [switch]$AdaptiveDistance,
    [switch]$CutawayCulling,
    [switch]$ScreenOcclusion,
    [switch]$RegionBatching,
    [switch]$AsyncLod,
    [switch]$CameraLod,
    [ValidateSet(50,67,75,85,100)] [int]$RenderScale = 100,
    [ValidateSet(0,1024,2048,4096)] [int]$ShadowAtlas = 0,
    [switch]$PackedMesh,
    [switch]$LowCostTerrain,
    [switch]$SectionVisibility,
    [switch]$VertexCompression,
    [switch]$NativeMesher,
    [switch]$GameplayCamera,
    [switch]$CompactShadows,
    [switch]$PrintCommand
)
$ErrorActionPreference = 'Stop'
$project = $PSScriptRoot
$godot = Join-Path (Split-Path -Parent $project) 'godot-runtime\Godot_v4.7.2-stable_win64.exe'
if ($GodotPath) { $godot = $GodotPath }
# Profiles are explicit quality policies, not GPU capability guesses.
# Explicit switch values (including -Switch:$false) override presets.
$profileDefaults = @{
    Legacy = @{}
    Performance = @{ PackedMesh = $true; VertexCompression = $true; LowCostTerrain = $true; AdaptiveDistance = $true }
    Balanced = @{ PackedMesh = $true; VertexCompression = $true; AdaptiveDistance = $true }
    Quality = @{ PackedMesh = $true; VertexCompression = $true }
    Automatic = @{ PackedMesh = $true; VertexCompression = $true; AdaptiveDistance = $true }
}
foreach ($key in $profileDefaults[$GraphicsProfile].Keys) {
    if (-not $PSBoundParameters.ContainsKey($key)) { Set-Variable -Name $key -Value $profileDefaults[$GraphicsProfile][$key] }
}
$requestedRenderer = $Renderer
if ($Renderer -eq 'Automatic' -and -not $PrintCommand) {
    if (-not (Test-Path -LiteralPath $godot -PathType Leaf)) { throw "Godot executable not found: $godot" }
    . (Join-Path $project 'scripts/debug/renderer_selection.ps1')
    $Renderer = Resolve-OutpostRenderer -Probe { param($candidate) Test-OutpostRenderer -Executable $godot -Project $project -Candidate $candidate }
    Write-Host "Automatic renderer selected: $Renderer"
}
$renderArgs = switch ($Renderer) {
    'Automatic' { @() }
    'OpenGL' { @('--rendering-method','gl_compatibility','--rendering-driver','opengl3') }
    'VulkanMobile' { @('--rendering-method','mobile','--rendering-driver','vulkan') }
    'VulkanForwardPlus' { @('--rendering-method','forward_plus','--rendering-driver','vulkan') }
}
$saveRoot = Join-Path $project '.playtest-saves'
if ($SaveSlot -ne 'default') { $saveRoot = Join-Path (Join-Path $project '.playtest-saves-slots') $SaveSlot }
$launchArgs = @('--path', $project) + $renderArgs + @('res://scenes/main.tscn')
if ($PrintCommand) {
    [pscustomobject]@{ executable = $godot; arguments = $launchArgs; save_root = $saveRoot; requested_renderer = $requestedRenderer; probe_order = $(if ($requestedRenderer -eq 'Automatic') { @("VulkanMobile","OpenGL") } else { @() }); region_batching = [bool]$RegionBatching; packed_mesh = [bool]$PackedMesh; low_cost_terrain = [bool]$LowCostTerrain; section_visibility = [bool]$SectionVisibility; vertex_compression = [bool]$VertexCompression; graphics_profile = $GraphicsProfile; adaptive_distance = [bool]$AdaptiveDistance; target_fps = $TargetFps; cutaway_culling = [bool]$CutawayCulling; native_mesher = [bool]$NativeMesher; screen_occlusion = [bool]$ScreenOcclusion; async_lod = [bool]$AsyncLod; camera_lod = [bool]$CameraLod; render_scale = $RenderScale; shadow_atlas = $ShadowAtlas; gameplay_camera = [bool]$GameplayCamera; compact_shadows = [bool]$CompactShadows } | ConvertTo-Json -Compress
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
$env:OUTPOST_ASYNC_LOD = if ($AsyncLod) { '1' } else { '0' }
$env:OUTPOST_CAMERA_LOD = if ($CameraLod) { '1' } else { '0' }
$env:OUTPOST_PACKED_MESH = if ($PackedMesh) { '1' } else { '0' }
$env:OUTPOST_LOW_COST_TERRAIN = if ($LowCostTerrain) { '1' } else { '0' }
$env:OUTPOST_SECTION_VISIBILITY = if ($SectionVisibility) { '1' } else { '0' }
$env:OUTPOST_VERTEX_COMPRESSION = if ($VertexCompression) { '1' } else { '0' }
$env:OUTPOST_NATIVE_MESHER = if ($NativeMesher) { '1' } else { '0' }
$env:OUTPOST_GRAPHICS_PROFILE = $GraphicsProfile.ToLowerInvariant()
$env:OUTPOST_ADAPTIVE_DISTANCE = if ($AdaptiveDistance) { '1' } else { '0' }
$env:OUTPOST_CUTAWAY_CULLING = if ($CutawayCulling) { '1' } else { '0' }
$env:OUTPOST_SCREEN_OCCLUSION = if ($ScreenOcclusion) { '1' } else { '0' }
$env:OUTPOST_GAMEPLAY_CAMERA = if ($GameplayCamera) { '1' } else { '0' }
$env:OUTPOST_COMPACT_SHADOWS = if ($CompactShadows) { '1' } else { '0' }
$env:OUTPOST_RENDER_SCALE = [string]$RenderScale
$env:OUTPOST_SHADOW_ATLAS = [string]$ShadowAtlas
$env:OUTPOST_TARGET_FPS = [string]$TargetFps
$env:OUTPOST_PLAYABLE_WORLD = '0'
Write-Host "Outpost requested renderer: $Renderer (verify actual API with .renderer)"
& $godot @launchArgs
exit $LASTEXITCODE
