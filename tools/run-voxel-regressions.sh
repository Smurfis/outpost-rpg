#!/usr/bin/env bash
# Run from repository root. No native extension is required for pure tests.
set -euo pipefail
godot="${1:?Pass the Godot executable path}"
mode="${2:-pure}"
logs="${VOXEL_TEST_LOG_DIR:-.voxel-test-logs}"
mkdir -p "$logs"
check() {
  local name="$1" marker="$2"; shift 2
  timeout 180 "$godot" --headless --path . "$@" 2>&1 | tee "$logs/$name.log"
  if grep -Ei 'SCRIPT ERROR|Parse Error|Failed to load script|Invalid call|Invalid access|TEST FAILED' "$logs/$name.log"; then
    echo "Script/runtime failure: $name"; return 1
  fi
  grep -Fq "$marker" "$logs/$name.log"
}
if [[ "$mode" == pure || "$mode" == all ]]; then
  while IFS='|' read -r name marker; do
    check "$name" "$marker" --script "res://tests/$name.gd"
  done <<'SUITES'
voxel_block_catalog_test|VOXEL BLOCK CATALOG TEST PASS
voxel_block_mining_test|VOXEL MINING TEST PASS
voxel_terrain_query_test|VOXEL TERRAIN QUERY TEST PASS
voxel_edit_ledger_test|VOXEL EDIT LEDGER TEST PASS
voxel_journal_pack_test|VOXEL JOURNAL PACK TEST PASS
voxel_build_target_test|VOXEL BUILD TARGET TEST PASS
voxel_gravity_test|VOXEL GRAVITY TEST PASS
voxel_water_flow_test|VOXEL WATER FLOW TEST PASS
voxel_water_surface_test|VOXEL WATER SURFACE TEST PASS
voxel_outpost_hub_test|VOXEL OUTPOST HUB TEST PASS
voxel_portal_registry_test|VOXEL PORTAL REGISTRY TEST PASS
voxel_portal_presentation_test|VOXEL PORTAL PRESENTATION TEST PASS
voxel_scene_script_test|VOXEL SCENE SCRIPT TEST PASS
voxel_shape_mesh_test|VOXEL SHAPE MESH TEST PASS
voxel_natural_profile_test|VOXEL NATURAL PROFILE TEST PASS
voxel_cave_profile_test|VOXEL CAVE PROFILE TEST PASS
voxel_ore_drop_test|VOXEL ORE DROP TEST PASS
voxel_forest_profile_test|VOXEL FOREST PROFILE TEST PASS
voxel_tree_felling_test|VOXEL TREE FELLING TEST PASS
voxel_settlement_profile_test|VOXEL SETTLEMENT PROFILE TEST PASS
voxel_prop_harvest_test|VOXEL PROP HARVEST TEST PASS
voxel_rpg_integration_test|VOXEL RPG INTEGRATION TEST PASS
voxel_rpg_equipment_test|VOXEL RPG EQUIPMENT TEST PASS
voxel_native_city_plan_test|VOXEL NATIVE CITY PLAN TEST PASS
voxel_rpg_bags_test|VOXEL RPG BAGS TEST PASS
voxel_native_city_navigation_test|VOXEL NATIVE CITY NAVIGATION TEST PASS
voxel_rpg_mastery_test|VOXEL RPG MASTERY TEST PASS
voxel_rpg_death_test|VOXEL RPG DEATH TEST PASS
voxel_exploration_map_test|VOXEL EXPLORATION MAP TEST PASS
voxel_diorama_map_test|VOXEL DIORAMA MAP TEST PASS
voxel_native_camera_aperture_test|VOXEL NATIVE CAMERA APERTURE TEST PASS
voxel_native_distant_lod_test|VOXEL NATIVE DISTANT LOD TEST PASS
voxel_rpg_consumables_test|VOXEL RPG CONSUMABLES TEST PASS
voxel_rpg_starter_quest_test|VOXEL RPG STARTER QUEST TEST PASS
voxel_creator_editor_test|VOXEL CREATOR EDITOR TEST PASS
voxel_native_touch_controls_test|VOXEL NATIVE TOUCH CONTROLS TEST PASS
voxel_generation_benchmark_test|VOXEL GENERATION BENCHMARK TEST PASS
voxel_native_perf_test|VOXEL NATIVE PERF TEST PASS
SUITES
fi
if [[ "$mode" == native || "$mode" == all ]]; then
  native_args=()
  if [[ "${VOXEL_NATIVE_GREEDY:-0}" == 1 ]]; then
    native_args+=(--native-greedy)
    export OUTPOST_REQUIRE_FORK_GREEDY=1
  fi
  for phase in intent terrain; do
    slot="ci_${phase}_$(date +%s)_$RANDOM"
    for step in "$phase" recover read; do
      marker="VOXEL RECOVERY TEST PASS: $step"
      [[ "$step" != "$phase" ]] || marker="VOXEL RECOVERY INTERRUPT: $phase"
      check "recovery_${phase}_$step" "$marker" res://scenes/outpost_voxel_recovery_test.tscn -- "--outpost-edit-test=$step" "--outpost-edit-slot=$slot" "${native_args[@]}"
    done
  done
  check native_scene_scripts "VOXEL SCENE SCRIPT TEST PASS" --script res://tests/voxel_scene_script_test.gd
  check water_native "VOXEL WATER NATIVE TEST PASS" res://scenes/outpost_water_voxel_playtest.tscn -- "--water-test-slot=ci_water_$(date +%s)_$RANDOM" "${native_args[@]}"
  check hub_native "VOXEL NATIVE HUB TEST PASS" res://scenes/outpost_native_hub_test.tscn -- "--hub-test-slot=ci_hub_$(date +%s)_$RANDOM" "${native_args[@]}"
  check rpg_native "VOXEL RPG NATIVE TEST PASS" res://scenes/outpost_rpg_native_test.tscn -- "--rpg-native-slot=ci_rpg_$(date +%s)_$RANDOM" --native-touch "${native_args[@]}"
  check city_native "VOXEL CITY NATIVE TEST PASS" res://scenes/outpost_city_native_test.tscn -- "--city-native-slot=ci_city_$(date +%s)_$RANDOM" "${native_args[@]}"
  check city_local_cutaway "VOXEL CITY LOCAL CUTAWAY PASS" res://scenes/outpost_city_native_test.tscn -- "--city-native-slot=ci_localcut_$(date +%s)_$RANDOM" --native-local-cutaway --native-distant-lod --native-water "${native_args[@]}"
  grep -Fq "VOXEL CITY NATIVE TEST PASS" "$logs/city_local_cutaway.log"
  grep -Fq "VOXEL CITY NATIVE LOD UNDERGROUND PASS" "$logs/city_local_cutaway.log"
  grep -Fq "VOXEL CITY NATIVE WATER PASS" "$logs/city_local_cutaway.log"
  slot="ci_mixed_$(date +%s)_$RANDOM"
  for step in write read; do
    check "mixed_native_$step" "VOXEL MIXED NATIVE TEST PASS: $step" res://scenes/outpost_voxel_mixed_native_test.tscn -- "--mixed-native-slot=$slot" "--mixed-native-phase=$step" "${native_args[@]}"
  done
  check voxel_mesher_comparison "VOXEL MESHER BENCHMARK TEST PASS" --script res://tests/voxel_mesher_comparison.gd
fi
echo "VOXEL REGRESSION SUITE PASS ($mode)"
