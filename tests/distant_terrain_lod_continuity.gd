extends SceneTree

const DATA = preload("res://scripts/world/expansion_terrain_data.gd")
const LOD = preload("res://scripts/world/distant_terrain_lod.gd")
const MESH = preload("res://scripts/world/distant_terrain_lod_mesh.gd")
var failures := 0

func _initialize() -> void:
	call_deferred("_run")

func _check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		push_error(message)

func _geometry() -> void:
	var source := DATA.new(64012,DATA.OUTPOST_PROFILE)
	for step: int in [MESH.FINE,MESH.COARSE]:
		for side in range(4):
			var arrays := MESH.build(source,Vector2i(-9,30),step)
			var base: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX].duplicate()
			_check(MESH.append_skirts(source,Vector2i(-9,30),arrays,1<<side)==8,"Expected eight curtain triangles")
			var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
			_check(vertices.size()==base.size()+24 and vertices.size()==normals.size(),"Curtain array size mismatch")
			for i in range(base.size(),vertices.size(),3):
				_check((vertices[i+2]-vertices[i]).cross(vertices[i+1]-vertices[i]).normalized().dot(normals[i])>0.99,"Curtain winding")
				for j in range(i,i+3):
					var v := vertices[j]
					var boundary: float = [v.z,v.x,v.z,v.x][side]
					_check(is_equal_approx(boundary,16.0 if side in [1,2] else 0.0),"Curtain leaves owner boundary")
		var all := MESH.build(source,Vector2i(-9,30),step)
		_check(MESH.append_skirts(source,Vector2i(-9,30),all,15)==32,"Full curtain budget")
	_check(MESH.water_color(MESH.SEA,-3.0)!=MESH.water_color(MESH.SEA,-9.0),"Water depth not reflected")
	_check(MESH.water_color(MESH.SEA,-9.0)==MESH.water_color(MESH.SEA,-99.0),"Deep water tint not bounded")

func _cache_and_ownership() -> void:
	var lod := LOD.new()
	root.add_child(lod)
	_check(lod.configure(64012,DATA.OUTPOST_PROFILE,false,true),"Configure failed")
	var at := Vector3(-135.5,10,512.5)
	var excluded: Array[Vector2i] = []
	var ready: Array[Vector2i] = []
	var tile := Vector2i(-9,30)
	lod.tick(at,excluded)
	_check(lod.visible_cells().has(tile) and lod.stats().builds==1,"First mesh missing")
	excluded.append(tile)
	lod.tick(at,excluded,true,false)
	_check(lod.get_child_count()==0,"Physical ownership left proxy")
	excluded.clear()
	lod.tick(at,excluded)
	_check(lod.stats().builds==1 and lod.stats().cache_hits==1,"Unchanged mesh not reused")
	var neighbour := tile+Vector2i.UP
	excluded.append(neighbour)
	ready.append(neighbour)
	lod.tick(at,excluded,true,false,{},ready)
	_check(not lod.visible_cells().has(tile),"Changed curtain retained stale mesh")
	lod.tick(at,excluded,true,true,{},ready)
	_check(lod.stats().builds==2 and lod.visible_cells().has(tile),"Curtain variant not built")
	ready.clear()
	lod.tick(at,excluded,true,true,{},ready)
	_check(lod.stats().cache_hits==2,"Original curtain-free variant not reused")
	var child := lod.get_child(0) as MeshInstance3D
	var original_mesh := child.mesh
	_check(lod.set_haze(true),"Valid haze rejected")
	_check(child.material_override is ShaderMaterial and child.mesh==original_mesh,"Haze changed geometry")
	_check(not lod.set_haze(true,Color.WHITE,50,10),"Invalid fog interval accepted")
	_check(lod.set_haze(false) and child.material_override is StandardMaterial3D,"Haze not restored")
	for i in range(LOD.MAX_TILES):
		lod.tick(at,excluded)
	_check(lod.stats().cache_entries<=LOD.CACHE_LIMIT,"Cache exceeds bound")
	lod.tick(at,excluded,false)
	_check(lod.stats().cache_entries==0 and lod.get_child_count()==0,"Inactive world retained mesh cache")
	lod.queue_free()

func _run() -> void:
	_geometry()
	_cache_and_ownership()
	if failures==0: print("PASS distant terrain continuity and cache")
	quit(0 if failures==0 else 1)
