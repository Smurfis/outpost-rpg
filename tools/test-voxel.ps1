param(
    [string]$Godot = $env:GODOT_EXE,
    [switch]$Native,
    [switch]$NativeGreedy
)
$ErrorActionPreference = "Stop"
$root = Split-Path -Parent $PSScriptRoot
if (-not $Godot) {
    $Godot = Join-Path (Split-Path -Parent $root) "godot-runtime\Godot_v4.7.2-stable_win64_console.exe"
    if (-not (Test-Path -LiteralPath $Godot)) {
        $Godot = $Godot.Replace("_console.exe",".exe")
    }
}
if (-not (Test-Path -LiteralPath $Godot -PathType Leaf)) {
    throw "Godot not found: $Godot. Pass -Godot or set GODOT_EXE."
}
$logs = Join-Path $root ".voxel-test-logs"
New-Item -ItemType Directory -Path $logs -Force | Out-Null
function Invoke-CheckedGodot([string]$Name,[string]$Marker,[string[]]$SceneArgs) {
    $stdout = Join-Path $logs "$Name.log"
    $stderr = Join-Path $logs "$Name.stderr.log"
    $process = Start-Process -FilePath $Godot -ArgumentList (@("--headless","--path",('"' + $root + '"')) + $SceneArgs) -RedirectStandardOutput $stdout -RedirectStandardError $stderr -NoNewWindow -PassThru
    # Windows PowerShell needs a retained handle to read ExitCode after a timed wait.
    $null = $process.Handle
    if (-not $process.WaitForExit(180000)) {
        $process.Kill()
        throw "Timed out: $Name. Check $logs."
    }
    $process.Refresh()
    $output = (Get-Content -LiteralPath $stdout -Raw) + "`n" + (Get-Content -LiteralPath $stderr -Raw)
    if ($process.ExitCode -ne 0 -or $output -match 'SCRIPT ERROR|Parse Error|Failed to load script|Invalid call|Invalid access|TEST FAILED' -or -not $output.Contains($Marker)) {
        Write-Host $output
        throw "Failed: $Name. Check $logs."
    }
    Write-Host $Marker
}
$suites = @(
    "voxel_block_catalog_test|VOXEL BLOCK CATALOG TEST PASS",
    "voxel_block_mining_test|VOXEL MINING TEST PASS",
    "voxel_terrain_query_test|VOXEL TERRAIN QUERY TEST PASS",
    "voxel_edit_ledger_test|VOXEL EDIT LEDGER TEST PASS",
    "voxel_journal_pack_test|VOXEL JOURNAL PACK TEST PASS",
    "voxel_build_target_test|VOXEL BUILD TARGET TEST PASS",
    "voxel_gravity_test|VOXEL GRAVITY TEST PASS",
    "voxel_water_flow_test|VOXEL WATER FLOW TEST PASS",
    "voxel_water_surface_test|VOXEL WATER SURFACE TEST PASS",
    "voxel_outpost_hub_test|VOXEL OUTPOST HUB TEST PASS",
    "voxel_portal_registry_test|VOXEL PORTAL REGISTRY TEST PASS",
    "voxel_portal_presentation_test|VOXEL PORTAL PRESENTATION TEST PASS",
    "voxel_scene_script_test|VOXEL SCENE SCRIPT TEST PASS",
    "voxel_shape_mesh_test|VOXEL SHAPE MESH TEST PASS",
    "voxel_natural_profile_test|VOXEL NATURAL PROFILE TEST PASS",
    "voxel_cave_profile_test|VOXEL CAVE PROFILE TEST PASS",
    "voxel_ore_drop_test|VOXEL ORE DROP TEST PASS",
    "voxel_forest_profile_test|VOXEL FOREST PROFILE TEST PASS",
    "voxel_tree_felling_test|VOXEL TREE FELLING TEST PASS",
    "voxel_settlement_profile_test|VOXEL SETTLEMENT PROFILE TEST PASS",
    "voxel_prop_harvest_test|VOXEL PROP HARVEST TEST PASS",
    "voxel_rpg_integration_test|VOXEL RPG INTEGRATION TEST PASS",
    "voxel_rpg_equipment_test|VOXEL RPG EQUIPMENT TEST PASS",
    "voxel_native_city_plan_test|VOXEL NATIVE CITY PLAN TEST PASS",
    "voxel_rpg_bags_test|VOXEL RPG BAGS TEST PASS",
    "voxel_native_city_navigation_test|VOXEL NATIVE CITY NAVIGATION TEST PASS",
    "voxel_rpg_mastery_test|VOXEL RPG MASTERY TEST PASS",
    "voxel_rpg_death_test|VOXEL RPG DEATH TEST PASS",
    "voxel_exploration_map_test|VOXEL EXPLORATION MAP TEST PASS",
    "voxel_diorama_map_test|VOXEL DIORAMA MAP TEST PASS",
    "voxel_native_camera_aperture_test|VOXEL NATIVE CAMERA APERTURE TEST PASS",
    "voxel_native_distant_lod_test|VOXEL NATIVE DISTANT LOD TEST PASS",
    "voxel_rpg_consumables_test|VOXEL RPG CONSUMABLES TEST PASS",
    "voxel_rpg_starter_quest_test|VOXEL RPG STARTER QUEST TEST PASS",
    "voxel_creator_editor_test|VOXEL CREATOR EDITOR TEST PASS",
    "voxel_native_touch_controls_test|VOXEL NATIVE TOUCH CONTROLS TEST PASS",
    "voxel_generation_benchmark_test|VOXEL GENERATION BENCHMARK TEST PASS",
    "voxel_native_perf_test|VOXEL NATIVE PERF TEST PASS"
)
foreach ($entry in $suites) {
    $name,$marker = $entry.Split("|",2)
    Invoke-CheckedGodot $name $marker @("--script","res://tests/$name.gd")
}
if ($NativeGreedy -and -not $Native) { throw "-NativeGreedy requires -Native" }
if ($Native) {
    $nativeArgs = @()
    if ($NativeGreedy) { $nativeArgs += "--native-greedy" }
    foreach ($phase in @("intent","terrain")) {
        $slot = "test_" + [Guid]::NewGuid().ToString("N")
        foreach ($step in @($phase,"recover","read")) {
            $marker = if ($step -eq $phase) { "VOXEL RECOVERY INTERRUPT: $phase" } else { "VOXEL RECOVERY TEST PASS: $step" }
            Invoke-CheckedGodot "recovery_$($phase)_$step" $marker (@("res://scenes/outpost_voxel_recovery_test.tscn","--","--outpost-edit-test=$step","--outpost-edit-slot=$slot") + $nativeArgs)
        }
    }
    $slot = "test_" + [Guid]::NewGuid().ToString("N")
    Invoke-CheckedGodot "native_scene_scripts" "VOXEL SCENE SCRIPT TEST PASS" @("--script","res://tests/voxel_scene_script_test.gd")
    Invoke-CheckedGodot "water_native" "VOXEL WATER NATIVE TEST PASS" (@("res://scenes/outpost_water_voxel_playtest.tscn","--","--water-test-slot=$slot") + $nativeArgs)
    $slot = "test_" + [Guid]::NewGuid().ToString("N")
    Invoke-CheckedGodot "hub_native" "VOXEL NATIVE HUB TEST PASS" (@("res://scenes/outpost_native_hub_test.tscn","--","--hub-test-slot=$slot") + $nativeArgs)
    $slot = "test_" + [Guid]::NewGuid().ToString("N")
    Invoke-CheckedGodot "rpg_native" "VOXEL RPG NATIVE TEST PASS" (@("res://scenes/outpost_rpg_native_test.tscn","--","--rpg-native-slot=$slot","--native-touch") + $nativeArgs)
    $slot = "test_" + [Guid]::NewGuid().ToString("N")
    Invoke-CheckedGodot "city_native" "VOXEL CITY NATIVE TEST PASS" (@("res://scenes/outpost_city_native_test.tscn","--","--city-native-slot=$slot") + $nativeArgs)
    $slot = "test_" + [Guid]::NewGuid().ToString("N")
    Invoke-CheckedGodot "city_local_cutaway" "VOXEL CITY LOCAL CUTAWAY PASS" (@("res://scenes/outpost_city_native_test.tscn","--","--city-native-slot=$slot","--native-local-cutaway","--native-distant-lod","--native-water") + $nativeArgs)
    if (-not (Select-String -LiteralPath (Join-Path $logs "city_local_cutaway.log") -SimpleMatch "VOXEL CITY NATIVE TEST PASS" -Quiet)) { throw "Local cutaway city traversal did not finish" }
    if (-not (Select-String -LiteralPath (Join-Path $logs "city_local_cutaway.log") -SimpleMatch "VOXEL CITY NATIVE LOD UNDERGROUND PASS" -Quiet)) { throw "Native LOD underground check missing" }
    if (-not (Select-String -LiteralPath (Join-Path $logs "city_local_cutaway.log") -SimpleMatch "VOXEL CITY NATIVE WATER PASS" -Quiet)) { throw "Native water integration check missing" }
    $slot = "test_" + [Guid]::NewGuid().ToString("N")
    foreach ($step in @("write","read")) {
        Invoke-CheckedGodot "mixed_native_$step" "VOXEL MIXED NATIVE TEST PASS: $step" (@("res://scenes/outpost_voxel_mixed_native_test.tscn","--","--mixed-native-slot=$slot","--mixed-native-phase=$step") + $nativeArgs)
    }
    $oldRequire = $env:OUTPOST_REQUIRE_FORK_GREEDY
    if ($NativeGreedy) { $env:OUTPOST_REQUIRE_FORK_GREEDY = "1" }
    try {
        Invoke-CheckedGodot "voxel_mesher_comparison" "VOXEL MESHER BENCHMARK TEST PASS" @("--script","res://tests/voxel_mesher_comparison.gd")
    } finally {
        if ($null -eq $oldRequire) { Remove-Item Env:OUTPOST_REQUIRE_FORK_GREEDY -ErrorAction SilentlyContinue } else { $env:OUTPOST_REQUIRE_FORK_GREEDY = $oldRequire }
    }
}
Write-Host "VOXEL REGRESSION SUITE PASS"
