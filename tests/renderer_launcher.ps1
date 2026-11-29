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
Write-Output 'RENDERER LAUNCHER RESULT: 0 failures'
