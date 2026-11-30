$ErrorActionPreference = 'Stop'
$launcher = Join-Path (Split-Path -Parent $PSScriptRoot) 'playtest.ps1'
$cases = @(
    @{ Name = 'OpenGL'; Method = 'gl_compatibility'; Driver = 'opengl3' },
    @{ Name = 'VulkanMobile'; Method = 'mobile'; Driver = 'vulkan' },
    @{ Name = 'VulkanForwardPlus'; Method = 'forward_plus'; Driver = 'vulkan' }
)
foreach ($case in $cases) {
    $plan = & $launcher -Renderer $case.Name -SaveSlot 'renderer-test' -PrintCommand | ConvertFrom-Json
    $expected = @('--path', (Split-Path -Parent $PSScriptRoot), '--rendering-method', $case.Method, '--rendering-driver', $case.Driver, 'res://scenes/main.tscn')
    if (($plan.arguments -join '|') -ne ($expected -join '|')) { throw "Wrong arguments for $($case.Name)" }
    if ($plan.requested_renderer -ne $case.Name -or (Split-Path -Leaf $plan.save_root) -ne 'renderer-test') { throw 'Wrong renderer/save profile' }
}
$default = & $launcher -PrintCommand | ConvertFrom-Json
if ($default.requested_renderer -ne 'OpenGL' -or (Split-Path -Leaf $default.save_root) -ne '.playtest-saves') { throw 'Default compatibility changed' }
if ($default.region_batching -or $default.packed_mesh -or $default.low_cost_terrain -or $default.section_visibility -or $default.vertex_compression) { throw 'Experimental profile changed defaults' }
$opt = & $launcher -Renderer VulkanMobile -RegionBatching -PackedMesh -LowCostTerrain -SectionVisibility -VertexCompression -PrintCommand | ConvertFrom-Json
if (-not ($opt.region_batching -and $opt.packed_mesh -and $opt.low_cost_terrain -and $opt.section_visibility -and $opt.vertex_compression)) { throw 'Missing experimental flag' }
if ($default.graphics_profile -ne 'Legacy' -or $default.adaptive_distance -or $default.cutaway_culling) { throw 'Legacy quality default changed' }
$auto = & $launcher -GraphicsProfile Automatic -TargetFps 60 -PrintCommand | ConvertFrom-Json
if ($auto.requested_renderer -ne 'OpenGL' -or -not $auto.adaptive_distance -or -not $auto.packed_mesh -or -not $auto.vertex_compression -or $auto.low_cost_terrain -or $auto.target_fps -ne 60) { throw 'Automatic profile wrong' }
$perf = & $launcher -GraphicsProfile Performance -VertexCompression:$false -CutawayCulling -PrintCommand | ConvertFrom-Json
if (-not $perf.low_cost_terrain -or $perf.vertex_compression -or -not $perf.adaptive_distance -or -not $perf.cutaway_culling) { throw 'Explicit override failed' }
$apiAuto = & $launcher -Renderer Automatic -PrintCommand | ConvertFrom-Json
if ($apiAuto.requested_renderer -ne 'Automatic' -or ($apiAuto.probe_order -join '|') -ne 'VulkanMobile|OpenGL') { throw 'Automatic dry-run contract' }
. (Join-Path (Split-Path -Parent $PSScriptRoot) 'scripts/debug/renderer_selection.ps1')
if ((Resolve-OutpostRenderer { param($c) $c -eq 'VulkanMobile' }) -ne 'VulkanMobile') { throw 'Vulkan preference' }
if ((Resolve-OutpostRenderer { param($c) $c -eq 'OpenGL' }) -ne 'OpenGL') { throw 'Fallback failed' }
$rejected = $false
try { Resolve-OutpostRenderer { param($c) $false } | Out-Null } catch { $rejected = $true }
if (-not $rejected) { throw 'Both failed must not start game' }
if ($default.native_mesher) { throw 'Native must remain opt-in' }
$native = & $launcher -NativeMesher -PrintCommand | ConvertFrom-Json
if (-not $native.native_mesher) { throw 'Native flag missing' }
if ($default.screen_occlusion) { throw 'Screen occlusion must remain opt-in' }
$screen = & $launcher -ScreenOcclusion -PrintCommand | ConvertFrom-Json
if (-not $screen.screen_occlusion) { throw 'Screen occlusion flag missing' }
if ($default.async_lod) { throw 'Async LOD must remain opt-in' }
$async = & $launcher -AsyncLod -PrintCommand | ConvertFrom-Json
if (-not $async.async_lod) { throw 'Async LOD flag missing' }
if ($default.gameplay_camera -or $default.compact_shadows) { throw 'Camera/shadow budget must remain opt-in' }
$camera = & $launcher -GameplayCamera -CompactShadows -PrintCommand | ConvertFrom-Json
if (-not $camera.gameplay_camera -or -not $camera.compact_shadows) { throw 'Camera/shadow flag missing' }
if ($default.camera_lod) { throw 'Camera LOD must remain opt-in' }
$cameraLod = & $launcher -CameraLod -GameplayCamera -PrintCommand | ConvertFrom-Json
if (-not $cameraLod.camera_lod -or -not $cameraLod.gameplay_camera) { throw 'Camera LOD flag missing' }
if ($default.render_scale -ne 100 -or $default.shadow_atlas -ne 0) { throw 'Quality overrides must remain opt-in' }
$quality = & $launcher -RenderScale 75 -ShadowAtlas 1024 -PrintCommand | ConvertFrom-Json
if ($quality.render_scale -ne 75 -or $quality.shadow_atlas -ne 1024) { throw 'Quality flags missing' }
Write-Output 'RENDERER LAUNCHER RESULT: 0 failures'
