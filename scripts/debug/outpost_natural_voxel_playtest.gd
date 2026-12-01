extends "res://scripts/debug/outpost_voxel_playtest.gd"
## Separate opt-in world: never reinterpret the old heightmap database.
## Runtime compilation avoids a native-class dependency when the plugin is absent.
const GENERATOR_SOURCE := """extends VoxelGeneratorScript
const PROFILE = preload("res://scripts/world/voxel_natural_profile.gd")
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
	return "outpost_natural_seed64012_v1.sqlite"

func _journal_folder() -> String:
	return "user://voxel_tools_lab/inventory_natural_v1"

func _create_generator():
	if not ClassDB.class_exists("VoxelGeneratorScript"):
		return null
	var script := GDScript.new()
	script.source_code = GENERATOR_SOURCE
	if script.reload() != OK or not script.can_instantiate():
		return null
	return script.new()
