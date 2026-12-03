extends SceneTree
const ISLAND = preload("res://scripts/world/fractal_archipelago_data.gd")
const STREAM = preload("res://scripts/world/voxel_physical_stream.gd")
const STORE = preload("res://scripts/world/voxel_section_store.gd")
var camera: Camera3D

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var source := ISLAND.new(64013,true)
	source.plan_trails(0)
	var road: Vector2i = Vector2i.MAX
	for candidate: Vector2i in source.planned_roads:
		if source.top_tile(candidate.x,candidate.y) in [5,6]:
			road = candidate
			break
	if road == Vector2i.MAX:
		_fail("Original island trail planner produced no path")
		return
	var shore := Vector2i.MAX
	for z in range(20,105):
		for x in range(125,220):
			if source.top_tile(x,z) in [16,17] and source.is_land_at(x+0.5,z+0.5):
				shore = Vector2i(x,z)
				break
		if shore != Vector2i.MAX: break
	if shore == Vector2i.MAX:
		_fail("No original island shoreline found")
		return
	var stream := STREAM.new()
	stream.native_section_collision_enabled = true
	root.add_child(stream)
	if not stream.configure(64013,"",1,"",96,false,true,source.planned_roads):
		_fail("Island stream unavailable")
		return
	if DisplayServer.get_name() != "headless":
		camera = Camera3D.new()
		root.add_child(camera)
		camera.projection = Camera3D.PROJECTION_ORTHOGONAL
		camera.size = 9
		camera.current = true
		var light := DirectionalLight3D.new()
		light.rotation_degrees = Vector3(-55,-35,0)
		root.add_child(light)
	for item in [{"name":"path","at":road},{"name":"shore","at":shore}]:
		var at: Vector2i = item.at
		var height := source.height_at(at.x,at.y)
		var section := STORE.section_of(Vector3i(at.x,height-1,at.y))
		if not stream.show_section(section) or not await _wait(stream,section):
			_fail("Section did not publish: "+str(item.name))
			return
		var key := STORE.section_key(section.x,section.y,section.z)
		var visual := stream.publisher.residents[key].get_node("PhysicalVisual") as MeshInstance3D
		var arrays := visual.mesh.surface_get_arrays(0)
		var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var tiles: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV2]
		var expected := source.top_tile(at.x,at.y)
		var found := false
		for i in range(0,points.size(),3):
			var center := (points[i]+points[i+1]+points[i+2])/3.0+Vector3(section*16)
			var normal := (points[i+1]-points[i]).cross(points[i+2]-points[i])
			if normal.y > 0.9 and _covers(points, i, section, at) and is_equal_approx(center.y,float(height)) and int(tiles[i].x)==expected:
				found = true
				break
		if not found:
			_fail("Original atlas tile missing at "+str(at)+" expected "+str(expected))
			return
		var ray := PhysicsRayQueryParameters3D.create(Vector3(at.x+0.5,height+2,at.y+0.5),Vector3(at.x+0.5,height-2,at.y+0.5),1)
		var hit := root.world_3d.direct_space_state.intersect_ray(ray)
		if hit.is_empty() or not is_equal_approx(hit.position.y,float(height)):
			_fail("Atlas floor differs from collision at "+str(at))
			return
		if camera != null:
			var focus := Vector3(at.x+0.5,height,at.y+0.5)
			camera.position=focus+Vector3(8,16,8)
			camera.look_at(focus)
			await process_frame
			await RenderingServer.frame_post_draw
			if root.get_texture().get_image().save_png("user://island-atlas-"+str(item.name)+".png") != OK:
				_fail("Capture failed")
				return
		print("ISLAND ATLAS REGION ",item.name," at=",at," tile=",expected)
		if item.name == "path":
			var edited := Vector3i(at.x,height-1,at.y)
			if not stream.request_edit(edited,2) or not await _wait(stream,section):
				_fail("Could not publish dirt on original island surface")
				return
			visual = stream.publisher.residents[key].get_node("PhysicalVisual") as MeshInstance3D
			arrays = visual.mesh.surface_get_arrays(0)
			points = arrays[Mesh.ARRAY_VERTEX]
			tiles = arrays[Mesh.ARRAY_TEX_UV2]
			found = false
			for i in range(0,points.size(),3):
				var center := (points[i]+points[i+1]+points[i+2])/3.0+Vector3(section*16)
				var normal := (points[i+1]-points[i]).cross(points[i+2]-points[i])
				if normal.y > 0.9 and _covers(points, i, section, at) and is_equal_approx(center.y,float(height)) and int(tiles[i].x)==3:
					found = true
					break
			if not found:
				_fail("Edited dirt tile missing")
				return
			if camera != null:
				await process_frame
				await RenderingServer.frame_post_draw
				if root.get_texture().get_image().save_png("user://island-atlas-dirt.png") != OK:
					_fail("Dirt capture failed")
					return
			print("ISLAND ATLAS REGION edited dirt at=",at," tile=3")
		stream.hide_section(section)
	print("ISLAND ATLAS REGIONS PASS")
	stream.queue_free()
	await process_frame
	quit(0)

func _covers(points: PackedVector3Array, i: int, section: Vector3i, at: Vector2i) -> bool:
	var offset := Vector2(section.x * 16, section.z * 16)
	var p := Vector2(at.x + 0.5, at.y + 0.5)
	var a := Vector2(points[i].x,points[i].z) + offset
	var b := Vector2(points[i+1].x,points[i+1].z) + offset
	var c := Vector2(points[i+2].x,points[i+2].z) + offset
	var s1 := (b-a).cross(p-a)
	var s2 := (c-b).cross(p-b)
	var s3 := (a-c).cross(p-c)
	return (s1 >= 0.0 and s2 >= 0.0 and s3 >= 0.0) or (s1 <= 0.0 and s2 <= 0.0 and s3 <= 0.0)

func _wait(stream, section: Vector3i) -> bool:
	for i in 600:
		if stream.is_physics_ready(section): return true
		await physics_frame
	return false

func _fail(message: String) -> void:
	push_error("ISLAND ATLAS REGIONS FAIL: "+message)
	quit(1)
