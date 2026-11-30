extends SceneTree
const C=preload("res://scripts/world/renderer_camera_lod.gd")
const LOD=preload("res://scripts/world/distant_terrain_lod.gd")
const DATA=preload("res://scripts/world/expansion_terrain_data.gd")
const BUILDER=preload("res://scripts/world/distant_terrain_lod_mesh.gd")
const TREES=preload("res://scripts/world/distant_terrain_lod_trees.gd")
var failures:=0
func _initialize() -> void:
	call_deferred("_run")
func check(ok: bool,msg: String) -> void:
	if not ok:
		failures+=1
		push_error(msg)
func _run() -> void:
	var vp:=SubViewport.new()
	vp.size=Vector2i(1280,720)
	root.add_child(vp)
	var camera:=Camera3D.new()
	camera.projection=Camera3D.PROJECTION_ORTHOGONAL
	camera.size=19
	camera.far=72
	vp.add_child(camera)
	camera.make_current()
	var focus:=Vector3(728.5,42,720.5)
	camera.position=focus+Vector3(17,20,20)
	camera.look_at(focus)
	var center:=Vector2i(floori(focus.x)>>4,floori(focus.z)>>4)
	var candidates:=LOD.plan(center,{})
	var planes:=C.planes_for(camera)
	check(planes.size()==6,"Valid frustum")
	var filtered:=C.filter(candidates,camera,{})
	check(filtered.size()>0 and filtered.size()<candidates.size(),"View bounds reduce candidate tiles")
	var retained:=C.filter(candidates,camera,candidates)
	check(retained.size()>=filtered.size(),"Hysteresis retention")
	var source:=DATA.new(64012,DATA.UNDERGROUND_PROFILE)
	var checked_vertices:=0
	for cell: Vector2i in candidates:
		var arrays:=BUILDER.build(source,cell,candidates[cell])
		TREES.append_trees(source,cell,arrays)
		BUILDER.append_skirts(source,cell,arrays,15)
		for vertex: Vector3 in arrays[Mesh.ARRAY_VERTEX]:
			var point:=vertex+Vector3(cell.x*16,0,cell.y*16)
			var bounds:=C.column_bounds(cell)
			check(point.y>=bounds.position.y and point.y<=bounds.end.y,"Natural bound violation")
			if not camera.is_position_behind(point) and camera.is_position_in_frustum(point):
				check(filtered.has(cell),"Visible vertex outside selected plan")
			checked_vertices+=1
	camera.projection=Camera3D.PROJECTION_PERSPECTIVE
	check(C.filter(candidates,camera,{})==candidates,"Unsupported projection fails open")
	camera.projection=Camera3D.PROJECTION_ORTHOGONAL
	var lod:=LOD.new()
	vp.add_child(lod)
	check(lod.configure(64012,DATA.UNDERGROUND_PROFILE,true,true,true,true),"Worker configure")
	lod.tick(focus,[],true,true,{},[],camera)
	check(lod.wanted_count()==filtered.size(),"Planner uses frustum")
	var excluded: Array[Vector2i]=[]
	excluded.append(filtered.keys()[0])
	lod.retire_column(excluded[0])
	lod.tick(focus,excluded,true,false,{},[],camera)
	check(not lod._wanted.has(excluded[0]),"Physical ownership wins")
	lod.tick(focus,excluded,true,false)
	check(lod.wanted_count()==candidates.size()-1 and lod.stats().camera_filtered==0,"Unlock immediately restores full planning")
	print("CAMERA LOD candidates=%d filtered=%d retained=%d vertices=%d" % [candidates.size(),filtered.size(),retained.size(),checked_vertices])
	vp.queue_free()
	await process_frame
	print("RENDERER CAMERA LOD RESULT: %d failures"%failures)
	quit(1 if failures else 0)
