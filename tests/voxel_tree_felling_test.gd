extends SceneTree
const FELLING = preload("res://scripts/world/voxel_tree_felling.gd")
const PROFILE = preload("res://scripts/world/voxel_forest_profile.gd")
const QUERY = preload("res://scripts/world/voxel_terrain_query.gd")
const LEDGER = preload("res://scripts/world/voxel_edit_ledger.gd")
const CATALOG = preload("res://scripts/world/voxel_block_catalog.gd")
const SURFACE = preload("res://scripts/world/voxel_opaque_surface_mesh.gd")

class FakeTool extends RefCounted:
	var blocks := {}
	var missing := {}
	func is_area_editable(area: AABB) -> bool:
		return not missing.has(Vector3i(area.position))
	func get_voxel(cell: Vector3i) -> int:
		return int(blocks.get(cell,0))

func _initialize() -> void:
	var profile := PROFILE.new()
	var desc: Dictionary = {}
	for z in range(-8,9):
		for x in range(-8,9):
			if desc.is_empty():
				desc = profile.tree_descriptor(Vector2i(x,z))
	if desc.is_empty():
		push_error("No tree fixture")
		quit(1)
		return
	var root: Vector3i = desc.root
	var fake := FakeTool.new()
	var lo: Vector3i = desc.minimum
	var hi: Vector3i = desc.maximum
	for z in range(lo.z,hi.z):
		for y in range(lo.y,hi.y):
			for x in range(lo.x,hi.x):
				var p := Vector3i(x,y,z)
				var id := profile.tree_voxel(desc,p)
				if id != CATALOG.AIR:
					fake.blocks[p] = id
	fake.blocks[root + Vector3i.DOWN] = CATALOG.DIRT
	var query := QUERY.new(fake)
	var clear := func(_p:Vector3i) -> bool: return false
	var plan := FELLING.plan(query,profile,root,clear)
	if plan.status != "fell":
		push_error("Tree fixture did not produce a felling plan: " + str(plan))
		quit(1)
		return
	var ok := true
	var logs := 0
	var leaves := 0
	var seen := {}
	for entry in plan.cells:
		ok = ok and not seen.has(entry.cell) and fake.blocks[entry.cell] == entry.id
		seen[entry.cell] = true
		if entry.id == CATALOG.LOG:
			logs += 1
		else:
			leaves += 1
	ok = ok and logs == int(desc.height) and leaves > 0 and leaves <= LEDGER.STACK_LIMIT
	ok = ok and _check_surface_geometry(seen, fake.blocks, root)
	fake.missing[root+Vector3i.UP] = true
	ok = ok and FELLING.plan(query,profile,root,clear).status == "defer"
	fake.missing.clear()
	fake.blocks[root+Vector3i.UP+Vector3i.RIGHT] = CATALOG.STONE
	ok = ok and FELLING.plan(query,profile,root,clear).status == "ordinary"
	fake.blocks.erase(root+Vector3i.UP+Vector3i.RIGHT)
	var blocked := func(p:Vector3i) -> bool: return p == root+Vector3i.UP
	ok = ok and FELLING.plan(query,profile,root,blocked).status == "defer"
	# Persist felling without granting inventory, then replay and collect once.
	var folder := "user://voxel_tools_lab/tests/tree_%d_%d" % [Time.get_ticks_usec(), OS.get_process_id()]
	var ledger := LEDGER.new()
	ok = ok and ledger.open(folder,true)
	ok = ok and ledger.begin_tree_fell(root,plan.cells)
	var recovery := LEDGER.new()
	ok = ok and recovery.open(folder,false) and recovery.pending.kind == "tree_fell"
	ok = ok and recovery.finish() and recovery.count(CATALOG.WOOD) == LEDGER.STARTING_BLOCKS
	var wood_key := LEDGER.tree_drop_key(1,0)
	var leaves_key := LEDGER.tree_drop_key(1,1)
	ok = ok and recovery.ore_drops.get(wood_key,{}).get("amount",0) == logs
	ok = ok and recovery.ore_drops.get(leaves_key,{}).get("amount",0) == leaves
	ok = ok and recovery.begin_collect(wood_key)
	var next := LEDGER.new()
	ok = ok and next.open(folder,false) and next.finish()
	ok = ok and next.count(CATALOG.WOOD) == LEDGER.STARTING_BLOCKS + logs
	ok = ok and not next.begin_collect(wood_key)
	ok = ok and next.begin_collect(leaves_key) and next.finish() and next.count(CATALOG.LEAVES) == leaves
	var final := LEDGER.new()
	ok = ok and final.open(folder,false) and final.ore_drops.is_empty()
	ok = ok and final.count(CATALOG.WOOD) == LEDGER.STARTING_BLOCKS+logs and final.count(CATALOG.LEAVES) == leaves
	if not ok:
		push_error("VOXEL TREE FELLING TEST FAILED: " + folder)
		quit(1)
		return
	var absolute := ProjectSettings.globalize_path(folder)
	var dir := DirAccess.open(absolute)
	for filename in dir.get_files():
		dir.remove(filename)
	DirAccess.remove_absolute(absolute)
	print("VOXEL TREE FELLING TEST PASS")
	quit(0)

# Independent unit-face coverage: verify every exposed face exactly once,
# including material boundaries, negative coordinates and irregular canopies.
func _check_surface_geometry(seen: Dictionary, blocks: Dictionary, root: Vector3i) -> bool:
	var tree := {}
	for key in seen:
		tree[Vector3i(key) - root] = blocks[key]
	var solid := {}
	for z in range(-1, 2):
		for y in range(-1, 2):
			for x in range(-1, 2):
				solid[Vector3i(x, y, z)] = CATALOG.LOG
	var mixed := {Vector3i.ZERO: CATALOG.LOG, Vector3i.RIGHT: CATALOG.LEAVES, Vector3i.UP: CATALOG.LOG, Vector3i(-1, 0, 0): CATALOG.LEAVES}
	if SURFACE.rectangles(solid).size() != 6 or not SURFACE.rectangles({}).is_empty():
		return false
	for fixture in [solid, mixed, tree, {Vector3i(-3, -2, 1): CATALOG.LEAVES}]:
		var cells: Dictionary = fixture
		var expected := {}
		for key in cells:
			var p: Vector3i = key
			for direction in FELLING.NEIGHBORS:
				var n: Vector3i = direction
				if not cells.has(p + n):
					expected[[p, n]] = cells[p]
		var rects := SURFACE.rectangles(cells)
		var actual := {}
		for rect in rects:
			var n: Vector3i = rect.normal
			var du: Vector3i = rect.du
			var dv: Vector3i = rect.dv
			var width := int(Vector3(du).length())
			var height := int(Vector3(dv).length())
			var u := du / width
			var v := dv / height
			var p: Vector3i = rect.origin
			if n.x + n.y + n.z > 0:
				p -= n
			for y in range(height):
				for x in range(width):
					var face := [p + u * x + v * y, n]
					if actual.has(face):
						return false
					actual[face] = rect.id
		if actual != expected:
			return false
		var mesh := SURFACE.make_mesh(cells)
		var arrays := mesh.surface_get_arrays(0)
		var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
		var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
		if indices.size() != rects.size() * 6 or vertices.size() != rects.size() * 4:
			return false
		for i in range(0, indices.size(), 3):
			var a := indices[i]
			var b := indices[i + 1]
			var c := indices[i + 2]
			if (vertices[b] - vertices[a]).cross(vertices[c] - vertices[a]).dot(normals[a]) >= 0.0:
				return false
		print("OPAQUE SURFACE: cells=%d naive_triangles=%d exposed_triangles=%d greedy_triangles=%d" % [cells.size(), cells.size() * 12, expected.size() * 2, rects.size() * 2])
	return true
