extends SceneTree
## Explicit load catches failures hidden by an editor import or subclass error.
func _initialize() -> void:
	for path: String in ["res://scripts/debug/outpost_rpg_voxel_playtest.gd","res://scripts/debug/outpost_city_voxel_playtest.gd","res://scripts/debug/outpost_water_voxel_playtest.gd"]:
		var script: Script=load(path)
		if script==null or not script.can_instantiate():
			push_error("VOXEL SCENE SCRIPT TEST FAILED: "+path)
			quit(1)
			return
	print("VOXEL SCENE SCRIPT TEST PASS")
	quit(0)
