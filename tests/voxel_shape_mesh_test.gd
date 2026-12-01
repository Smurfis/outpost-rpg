extends SceneTree
const CATALOG = preload("res://scripts/world/voxel_block_catalog.gd")
const SHAPES = preload("res://scripts/world/voxel_shape_mesh.gd")
const LEDGER = preload("res://scripts/world/voxel_edit_ledger.gd")
const QUERY = preload("res://scripts/world/voxel_terrain_query.gd")

class FakeTool extends RefCounted:
	var blocks := {}
	func is_area_editable(_area: AABB) -> bool:
		return true
	func get_voxel(cell: Vector3i) -> int:
		return int(blocks.get(cell, 0))

func _initialize() -> void:
	var ok := true
	var cell := Vector3i(-3, 2, 4)
	for material in [1, 2]:
		for form in ["ramp", "slab"]:
			for rotation in range(4):
				var id := CATALOG.model_id(material, form, rotation)
				ok = ok and CATALOG.material_id(id) == material and CATALOG.shape(id) == form
				ok = ok and not CATALOG.full_support(id)
				var points := SHAPES.triangles(id)
				ok = ok and points.size() == (24 if form == "ramp" else 36)
				var mesh := SHAPES.make_mesh(id)
				ok = ok and mesh.get_surface_count() == 1 and mesh.surface_get_array_index_len(0) == points.size()
				for local in [Vector2(0.2, 0.3), Vector2(0.8, 0.7)]:
					var height := CATALOG.surface_height(id, local.x, local.y)
					var origin := Vector3(cell) + Vector3(local.x, 2, local.y)
					var hit := SHAPES.intersect(id, cell, origin, Vector3.DOWN, 3.0)
					ok = ok and not hit.is_empty() and hit.previous_position == cell + Vector3i.UP
					ok = ok and is_equal_approx(hit.get("distance", -1.0), 2.0 - height)
	var miss := SHAPES.intersect(9, Vector3i.ZERO, Vector3(-1, 0.75, 0.5), Vector3.RIGHT, 3.0)
	ok = ok and miss.is_empty()
	var side := SHAPES.intersect(9, Vector3i.ZERO, Vector3(-1, 0.25, 0.5), Vector3.RIGHT, 3.0)
	ok = ok and side.get("previous_position") == Vector3i.LEFT
	var fake := FakeTool.new()
	fake.blocks[cell] = 9
	var query := QUERY.new(fake)
	var ground := query.sample_ground(cell.x, cell.z, cell.y + 2, cell.y - 1)
	ok = ok and ground.status == "ground" and is_equal_approx(ground.height, 2.5)
	ok = ok and query.sample_footprint(Vector2i(cell.x, cell.z), Vector2i.ONE, cell.y + 2, cell.y - 1, 1).status == "partial_support"
	var ledger := LEDGER.new()
	var folder := "user://voxel_tools_lab/tests/shapes_%d_%d" % [Time.get_ticks_usec(), OS.get_process_id()]
	ok = ok and ledger.open(folder, true)
	ok = ok and ledger.begin(cell, 0, 8) and ledger.finish() and ledger.count(1) == 15
	ok = ok and ledger.begin(cell, 8, 0) and ledger.finish() and ledger.count(1) == 16
	var reopen := LEDGER.new()
	ok = ok and reopen.open(folder, false) and reopen.count(1) == 16
	if not ok:
		push_error("VOXEL SHAPE MESH TEST FAILED")
		quit(1)
		return
	var absolute := ProjectSettings.globalize_path(folder)
	var dir := DirAccess.open(absolute)
	for filename in dir.get_files():
		dir.remove(filename)
	DirAccess.remove_absolute(absolute)
	print("VOXEL SHAPE MESH TEST PASS")
	quit(0)
