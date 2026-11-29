extends SceneTree

const DATA = preload("res://scripts/world/expansion_terrain_data.gd")
const ECOLOGY = preload("res://scripts/world/continental_ecology_plan.gd")
const TERRAIN = preload("res://scripts/world/distant_terrain_lod_mesh.gd")
const TREES = preload("res://scripts/world/distant_terrain_lod_trees.gd")
const LOD = preload("res://scripts/world/distant_terrain_lod.gd")
var failures := 0

func _initialize() -> void:
	call_deferred("_run")

func _check(condition: bool,message: String) -> void:
	if not condition:
		failures += 1
		push_error(message)

func _height_fixture() -> void:
	var triangle := PackedVector3Array([Vector3(0,2,0),Vector3(4,6,0),Vector3(0,10,4)])
	_check(is_equal_approx(TREES.height_at(triangle,Vector2(1,1)),5.0),"Incorrect barycentric height")
	_check(is_equal_approx(TREES.height_at(triangle,Vector2(2,2)),8.0),"Incorrect diagonal edge height")
	_check(is_nan(TREES.height_at(triangle,Vector2(4,4))),"Outside triangle was admitted")
	_check(is_nan(TREES.height_at(PackedVector3Array(),Vector2.ZERO)),"Empty terrain accepted")

func _find_tree_cell(source: DATA) -> Vector2i:
	# Bounded deterministic search in the actual playable mainland.
	for z in range(16,56,4):
		for x in range(-44,45,4):
			var cell := Vector2i(x,z)
			var arrays := TERRAIN.build(source,cell,TERRAIN.FINE)
			if not TREES.select(source,cell,arrays[Mesh.ARRAY_VERTEX]).is_empty():
				return cell
	return Vector2i(9999,9999)

func _geometry(source: DATA,cell: Vector2i) -> void:
	var natural := {}
	for candidate: Dictionary in ECOLOGY.plan(source,cell.x,cell.y):
		if candidate.kind=="wood": natural[candidate.id]=candidate
	for step: int in [TERRAIN.FINE,TERRAIN.COARSE]:
		var arrays := TERRAIN.build(source,cell,step)
		var base: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX].duplicate()
		var selected := TREES.select(source,cell,base)
		_check(selected==TREES.select(source,cell,base),"Selection is not deterministic")
		_check(selected.size()<=TREES.MAX_TREES,"Tree budget exceeded")
		var ids := {}
		for tree: Dictionary in selected:
			_check(natural.has(tree.id) and not ids.has(tree.id),"Tree duplicated or not in ecology plan")
			ids[tree.id]=true
			if not natural.has(tree.id): continue
			var original: Dictionary = natural[tree.id]
			var at: Vector3 = tree.position
			var global_at: Vector3 = original.position
			_check(is_equal_approx(at.x+cell.x*16,global_at.x) and is_equal_approx(at.z+cell.y*16,global_at.z),"Natural X/Z changed")
			_check(tree.species==original.species and tree.size==original.size,"Species or size changed")
			_check(is_equal_approx(at.y,TREES.height_at(base,Vector2(at.x,at.z))),"Tree is floating")
			_check(absf(at.y-global_at.y)<=TREES.MAX_GROUND_ERROR and at.y>TERRAIN.SEA+1.0,"Unsupported tree")
		var count := TREES.append_trees(source,cell,arrays)
		var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
		var colors: PackedColorArray = arrays[Mesh.ARRAY_COLOR]
		_check(count==selected.size(),"Geometry count disagrees with plan")
		_check(vertices.size()==base.size()+count*TREES.MAX_TREE_TRIANGLES*3,"Unexpected geometry budget")
		_check(vertices.size()==normals.size() and vertices.size()==colors.size(),"Array lengths disagree")
		for i in range(base.size()):
			_check(vertices[i]==base[i],"Tree append mutated terrain")
		for i in range(base.size(),vertices.size(),3):
			var normal := (vertices[i+2]-vertices[i]).cross(vertices[i+1]-vertices[i]).normalized()
			_check(normal.dot(normals[i])>0.99,"Tree face reversed")
			for j in range(i,i+3):
				var p := vertices[j]
				_check(p.is_finite() and p.x>=0 and p.x<=16 and p.z>=0 and p.z<=16,"Tree leaves tile")
		var again := TERRAIN.build(source,cell,step)
		TREES.append_trees(source,cell,again)
		_check(arrays==again,"Tree mesh is not deterministic")

func _lifecycle(cell: Vector2i) -> void:
	var lod := LOD.new()
	root.add_child(lod)
	var at := Vector3(cell.x*16+0.5,10,(cell.y+2)*16+0.5)
	var excluded: Array[Vector2i] = []
	_check(lod.configure(64012,DATA.OUTPOST_PROFILE,true),"LOD configure failed")
	lod.tick(at,excluded)
	var stats: Dictionary = lod.stats()
	_check(stats.visible_tiles==1 and stats.builds==1 and stats.visible_trees>0,"Tree tile or telemetry absent")
	_check(stats.visible_trees<=TREES.MAX_TREES,"Visible tree budget exceeded")
	if lod.get_child_count()==1:
		var mesh_node := lod.get_child(0) as MeshInstance3D
		_check(mesh_node!=null and mesh_node.get_child_count()==0,"Unexpected gameplay child")
		if mesh_node!=null: _check(mesh_node.mesh.get_surface_count()==1,"Extra tree surface")
	excluded.append(cell)
	lod.tick(at,excluded,true,false)
	_check(lod.stats().visible_trees==0 and lod.stats().visible_tiles==0 and lod.stats().builds==1,"Ownership pause left trees or built another tile")
	excluded.clear()
	lod.tick(at,excluded,false)
	_check(lod.stats().visible_trees==0,"Inactive world kept trees")
	_check(lod.configure(64012,DATA.OUTPOST_PROFILE_V1,true),"v1 configure failed")
	_check(not lod.stats().vegetation_enabled and lod.stats().builds==0,"v1 tree mode or telemetry reset wrong")
	lod.queue_free()

func _harvest(source: DATA,cell: Vector2i) -> void:
	var arrays := TERRAIN.build(source,cell,TERRAIN.FINE)
	var selected := TREES.select(source,cell,arrays[Mesh.ARRAY_VERTEX])
	if selected.is_empty():
		_check(false,"Harvest fixture has no tree")
		return
	var id := str(selected[0].id)
	var hidden := PackedStringArray([id])
	_check(TREES.append_trees(source,cell,arrays,hidden)==selected.size()-1,"Harvest did not suppress exactly one ranked tree")
	var lod := LOD.new()
	root.add_child(lod)
	lod.configure(64012,DATA.OUTPOST_PROFILE,true)
	var at := Vector3(cell.x*16+0.5,10,(cell.y+2)*16+0.5)
	var excluded: Array[Vector2i] = []
	lod.tick(at,excluded)
	var before: int = lod.stats().visible_trees
	_check(before>0,"No initial trees")
	var snapshot := {cell:hidden}
	lod.tick(at,excluded,true,false,snapshot)
	_check(lod.stats().visible_trees==0 and lod.stats().visible_tiles==0,"Stale harvested tree remains when allocation paused")
	lod.tick(at,excluded,true,true,snapshot)
	_check(lod.stats().visible_trees==before-1 and lod.stats().builds==2,"Harvest variant not built")
	lod.tick(at,excluded)
	_check(lod.stats().visible_trees==before and lod.stats().cache_hits==1,"Regrowth did not restore cached variant")
	lod.queue_free()

func _run() -> void:
	_height_fixture()
	var source := DATA.new(64012,DATA.OUTPOST_PROFILE)
	var cell := _find_tree_cell(source)
	_check(cell!=Vector2i(9999,9999),"No ecology tree in bounded mainland fixture")
	if cell!=Vector2i(9999,9999):
		_geometry(source,cell)
		_lifecycle(cell)
		_harvest(source,cell)
	if failures==0: print("PASS distant vegetation grounding, geometry, budgets and lifecycle")
	quit(0 if failures==0 else 1)
