extends "res://scripts/debug/outpost_natural_voxel_playtest.gd"
## New generator identity, never change natural_v1 generation under old edits.
const CAVE_GENERATOR_SOURCE := """extends VoxelGeneratorScript
const PROFILE = preload("res://scripts/world/voxel_cave_profile.gd")
func _get_used_channels_mask() -> int:
	return 1
func _generate_block(out_buffer: VoxelBuffer, origin_in_voxels: Vector3i, lod: int) -> void:
	if lod != 0:
		out_buffer.fill(0, 0)
		return
	var profile := PROFILE.new()
	profile.fill_block(out_buffer, origin_in_voxels)
"""

func _database_filename() -> String:
	return "outpost_caves_seed64012_v1.sqlite"

func _journal_folder() -> String:
	return "user://voxel_tools_lab/inventory_caves_v1"

func _create_generator():
	if not ClassDB.class_exists("VoxelGeneratorScript"):
		return null
	var script := GDScript.new()
	script.source_code = CAVE_GENERATOR_SOURCE
	if script.reload() != OK or not script.can_instantiate():
		return null
	return script.new()
