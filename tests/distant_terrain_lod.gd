extends SceneTree

const DATA = preload("res://scripts/world/expansion_terrain_data.gd")
const BUILDER = preload("res://scripts/world/distant_terrain_lod_mesh.gd")
const LOD = preload("res://scripts/world/distant_terrain_lod.gd")
var failures := 0

func _initialize() -> void:
	call_deferred("_run")

func _check(condition: bool, message: String) -> void:
	if not condition:
		failures += 1
		push_error(message)

func _edge(arrays: Array, axis: int, coordinate: float) -> Dictionary:
	var result := {}
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var colors: PackedColorArray = arrays[Mesh.ARRAY_COLOR]
	for i in range(vertices.size()):
		var v := vertices[i]
		if is_equal_approx(v[axis], coordinate):
			var along := v.z if axis == 0 else v.x
			result[along] = [v.y, colors[i]]
	return result

func _geometry() -> void:
	var source := DATA.new(64012, DATA.OUTPOST_PROFILE)
	var cell := Vector2i(-9, 32)
	var fine := BUILDER.build(source, cell, BUILDER.FINE)
	var coarse := BUILDER.build(source, cell, BUILDER.COARSE)
	_check(BUILDER.build(source, cell, 3).is_empty(), "Unsupported stride accepted")
	_check(fine == BUILDER.build(source, cell, BUILDER.FINE), "Mesh must be deterministic")
	for step: int in [BUILDER.FINE, BUILDER.COARSE]:
		var arrays := BUILDER.build(source, cell, step)
		var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
		var colors: PackedColorArray = arrays[Mesh.ARRAY_COLOR]
		_check(vertices.size() == (192 if step == BUILDER.FINE else 72), "Unexpected triangle budget")
		_check(vertices.size() == normals.size() and normals.size() == colors.size(), "Attribute length mismatch")
		for i in range(vertices.size()):
			var v := vertices[i]
			var sample := source.column(cell.x * BUILDER.TILE + int(v.x), cell.y * BUILDER.TILE + int(v.z))
			_check(v.is_finite() and v.x >= 0 and v.x <= 16 and v.z >= 0 and v.z <= 16, "Invalid tile-local vertex")
			_check(is_equal_approx(v.y, maxf(float(sample.height), BUILDER.SEA)), "Height differs from shared source")
			_check(normals[i].is_finite() and normals[i].y > 0.0, "Invalid upward face normal")
		for i in range(0, vertices.size(), 3):
			_check((vertices[i + 2] - vertices[i]).cross(vertices[i + 1] - vertices[i]).y > 0.0, "Degenerate or reversed face")
	# Compare complete edge profiles (position AND vertex color) on both axes
	# and both sides. Signed negative addresses must not change the seam.
	for step: int in [BUILDER.FINE, BUILDER.COARSE]:
		var east := BUILDER.build(source, cell + Vector2i.RIGHT, step)
		var west := BUILDER.build(source, cell + Vector2i.LEFT, step)
		var south := BUILDER.build(source, cell + Vector2i.DOWN, step)
		var north := BUILDER.build(source, cell + Vector2i.UP, step)
		for arrays: Array in [fine, coarse]:
			_check(_edge(arrays, 0, 16.0).size() == 5, "Boundary must have five samples")
			_check(_edge(arrays, 0, 16.0) == _edge(east, 0, 0.0), "East seam")
			_check(_edge(arrays, 0, 0.0) == _edge(west, 0, 16.0), "West seam")
			_check(_edge(arrays, 2, 16.0) == _edge(south, 2, 0.0), "South seam")
			_check(_edge(arrays, 2, 0.0) == _edge(north, 2, 16.0), "North seam")
	var legacy := DATA.new(64012, DATA.OUTPOST_PROFILE_V1)
	_check(not BUILDER.build(legacy, cell, BUILDER.COARSE).is_empty(), "v1 source unsupported")

func _planning() -> void:
	var center := Vector2i(-9, 32)
	var planned := LOD.plan(center, {})
	_check(planned.size() == LOD.MAX_TILES, "Incorrect full-ring budget")
	_check(planned.get(center + Vector2i(2, 0)) == BUILDER.FINE, "Near LOD stride")
	_check(planned.get(center + Vector2i(5, 0)) == BUILDER.COARSE, "Far LOD stride")
	for dz in range(-1, 2):
		for dx in range(-1, 2):
			_check(not planned.has(center + Vector2i(dx, dz)), "Near physical column included")
	var excluded := center + Vector2i(3, 0)
	_check(not LOD.plan(center, {excluded: true}).has(excluded), "Explicit exclusion ignored")
	for origin: Vector2i in [Vector2i(5, 0), Vector2i(-6, 0), Vector2i(63, 63), Vector2i(-64, -64)]:
		for cell: Vector2i in LOD.plan(origin, {}):
			var x := cell.x * 16
			var z := cell.y * 16
			_check(x >= -1024 and x < 1024 and z >= -1024 and z < 1024, "Out-of-bounds proxy")
			_check(x < -96 or x >= 96 or z < -96 or z >= 96, "Protected starter proxy")

func _lifecycle() -> void:
	var lod := LOD.new()
	root.add_child(lod)
	_check(lod.configure(64012), "Configure failed")
	var at := Vector3(-135.5, 10, 512.5)
	var excluded: Array[Vector2i] = []
	lod.tick(at, excluded)
	_check(lod.visible_cells().size() == 1 and lod.pending_count() == LOD.MAX_TILES - 1, "One tile per tick")
	var first: Vector2i = lod.visible_cells().keys()[0]
	_check(first == Vector2i(-9, 30), "Negative floor division or deterministic priority")
	excluded.append(first)
	lod.tick(at, excluded, true, false)
	_check(not lod.visible_cells().has(first), "Ownership must retire proxy in same tick")
	_check(lod.visible_cells().is_empty(), "Budget pause must not allocate a replacement")
	for i in range(LOD.MAX_TILES):
		lod.tick(at, excluded)
	_check(lod.pending_count() == 0 and lod.visible_cells().size() == LOD.MAX_TILES - 1, "Ring failed to settle")
	_check(lod.get_child_count() == lod.visible_cells().size(), "Detached mesh count mismatch")
	for child in lod.get_children():
		_check(child is MeshInstance3D and child.get_child_count() == 0, "Non-visual child or collider created")
	# Old pending and visible tiles must not survive a distant teleport.
	var far := Vector3(700, 10, -700)
	excluded.clear()
	lod.tick(far, excluded)
	_check(lod.visible_cells().size() == 1, "Teleport retained stale meshes")
	for cell: Vector2i in lod.visible_cells():
		_check(maxi(absi(cell.x - 43), absi(cell.y + 44)) <= LOD.RADIUS, "Stale tile after teleport")
	lod.tick(far, excluded, false)
	_check(lod.get_child_count() == 0 and lod.pending_count() == 0, "Inactive overworld not cleared")
	lod.tick(Vector3.INF, excluded)
	_check(lod.get_child_count() == 0, "Invalid focus generated proxies")
	lod.tick(at, excluded)
	_check(not lod.configure(64012, "unknown"), "Unknown terrain profile accepted")
	_check(lod.get_child_count() == 0 and lod.pending_count() == 0, "Reconfigure did not clear")
	lod.queue_free()

func _run() -> void:
	_geometry()
	_planning()
	_lifecycle()
	if failures == 0:
		print("PASS distant terrain LOD geometry, seams, budgets and ownership")
	quit(0 if failures == 0 else 1)
