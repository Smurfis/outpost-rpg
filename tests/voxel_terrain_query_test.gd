extends SceneTree
const QUERY = preload("res://scripts/world/voxel_terrain_query.gd")

class FakeTool extends RefCounted:
	var blocks := {}
	var missing := {}
	func is_area_editable(area: AABB) -> bool:
		return not missing.has(Vector3i(area.position))
	func get_voxel(cell: Vector3i) -> int:
		return int(blocks.get(cell, 0))

func _initialize() -> void:
	var tool := FakeTool.new()
	var query := QUERY.new(tool)
	tool.blocks[Vector3i(0, 0, 0)] = 1
	tool.blocks[Vector3i(0, 5, 0)] = 2
	var upper := query.sample_ground(0, 0, 8, -2)
	var lower := query.sample_ground(0, 0, 4, -2)
	var ok: bool = upper.status == "ground" and upper.height == 6.0
	ok = ok and lower.status == "ground" and lower.height == 1.0
	ok = ok and query.sample_ground(0, 0, 5, -2).status == "start_inside_solid"
	tool.missing[Vector3i(0, 3, 0)] = true
	ok = ok and query.sample_ground(0, 0, 4, -2).status == "unloaded"
	ok = ok and query.sample_ground(1, 0, 4, -2).status == "no_ground"
	ok = ok and query.sample_ground(1, 0, 100, -2).status == "invalid_range"
	tool.blocks[Vector3i(1, 0, 0)] = 999
	ok = ok and query.sample_ground(1, 0, 4, -2).status == "unknown"
	ok = ok and QUERY.new().sample_cell(Vector3i.ZERO).status == "unloaded"
	if not ok:
		push_error("VOXEL TERRAIN QUERY TEST FAILED")
		quit(1)
		return
	print("VOXEL TERRAIN QUERY TEST PASS")
	quit(0)
