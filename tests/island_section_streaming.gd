extends SceneTree
const STREAM = preload("res://scripts/world/voxel_physical_stream.gd")
const STORE = preload("res://scripts/world/voxel_section_store.gd")
const ISLAND = preload("res://scripts/world/fractal_archipelago_data.gd")

func _initialize() -> void:
	call_deferred("_run")

func _ready_section(stream, section: Vector3i) -> bool:
	for tick in 600:
		if stream.is_physics_ready(section): return true
		await physics_frame
	return false

func _run() -> void:
	var save_path := "user://island-section-%d.json" % Time.get_ticks_usec()
	var wrong_identity := STREAM.new()
	if wrong_identity.configure(64013,save_path,1,"",96,false,true):
		_fail("Island sections accepted a mainland journal identity")
		wrong_identity.free()
		return
	wrong_identity.free()
	var stream := STREAM.new()
	stream.native_section_collision_enabled = true
	root.add_child(stream)
	if not stream.configure(64013,save_path,STREAM.ISLAND_TEST_GENERATOR_VERSION,"",96,false,true):
		_fail("Could not configure island section stream")
		return
	var section := Vector3i(10,0,3)
	if not stream.show_section(section) or not await _ready_section(stream,section):
		_fail("Island section did not publish with collision")
		return
	var key := STORE.section_key(section.x,section.y,section.z)
	var resident: Node = stream.publisher.residents[key]
	var native_body: Node
	for child in resident.get_children():
		if child is StaticBody3D: native_body = child
	if native_body == null or not native_body.get_meta("voxel_tools_collision",false):
		_fail("Original island did not publish native Voxel Tools collision")
		return
	var source := ISLAND.new(64013,true)
	var visual := resident.get_node_or_null("PhysicalVisual") as MeshInstance3D
	if visual == null or not visual.material_override is ShaderMaterial or not _check_atlas(visual,source,section):
		_fail("Published island faces do not use the original atlas tiles and world UVs")
		return
	if OS.get_environment("OUTPOST_CAPTURE_ISLAND_ATLAS") == "1" and DisplayServer.get_name() != "headless":
		await _capture_comparison(stream,source,section)
	var voxel := Vector3i(164,source.height_at(164,52)-1,52)
	if STORE.section_of(voxel) != section or not source.is_solid(voxel.x,voxel.y,voxel.z):
		_fail("Island fixture does not select the published solid surface")
		return
	var store = stream.streamer.world.voxels
	if store.voxel_at(voxel) == STORE.AIR:
		_fail("Published section did not use original island occupancy")
		return
	var original: int = store.voxel_at(voxel)
	var ray := PhysicsRayQueryParameters3D.create(Vector3(voxel)+Vector3(0.5,2,0.5),Vector3(voxel)+Vector3(0.5,-1,0.5),1)
	var before := root.world_3d.direct_space_state.intersect_ray(ray)
	if before.is_empty() or not is_equal_approx(before.position.y,float(voxel.y+1)):
		_fail("Original island surface collider is missing")
		return
	if not stream.request_edit(voxel,STORE.AIR) or not await _ready_section(stream,section):
		_fail("Island excavation did not publish")
		return
	var after := root.world_3d.direct_space_state.intersect_ray(ray)
	if store.voxel_at(voxel) != STORE.AIR or (not after.is_empty() and after.position.y >= voxel.y+0.5):
		_fail("Island occupancy and collision disagree after excavation")
		return
	if not stream.save_edits():
		_fail("Island edit could not be saved")
		return
	stream.queue_free()
	await process_frame
	await physics_frame
	var reloaded := STREAM.new()
	reloaded.native_section_collision_enabled = true
	root.add_child(reloaded)
	if not reloaded.configure(64013,save_path,STREAM.ISLAND_TEST_GENERATOR_VERSION,"",96,false,true) or not reloaded.show_section(section) or not await _ready_section(reloaded,section):
		_fail("Island edit reload failed")
		return
	if reloaded.streamer.world.voxels.voxel_at(voxel) != STORE.AIR or not reloaded.request_edit(voxel,original) or not await _ready_section(reloaded,section):
		_fail("Island excavation did not persist or restore")
		return
	var restored := root.world_3d.direct_space_state.intersect_ray(ray)
	if restored.is_empty() or not is_equal_approx(restored.position.y,float(voxel.y+1)):
		_fail("Restored island collider did not reappear")
		return
	print("ISLAND SECTION STREAMING PASS")
	reloaded.queue_free()
	await process_frame
	quit(0)

func _fail(message: String) -> void:
	push_error("ISLAND SECTION STREAMING FAIL: " + message)
	quit(1)

func _check_atlas(visual: MeshInstance3D, source, section: Vector3i) -> bool:
	var arrays := visual.mesh.surface_get_arrays(0)
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var uv: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
	var uv2: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV2]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	if vertices.size() != uv.size() or vertices.size() != uv2.size() or vertices.size() != normals.size():
		print("ATLAS ARRAY SIZES ",vertices.size()," ",uv.size()," ",uv2.size()," ",normals.size())
		return false
	for i in range(0,vertices.size(),3):
		var world := (vertices[i]+vertices[i+1]+vertices[i+2])/3.0 + Vector3(section*16)
		var normal := (vertices[i+1]-vertices[i]).cross(vertices[i+2]-vertices[i]).normalized()
		var cell := Vector3i((world - normal*0.01).floor())
		var expected: int = source.top_tile(cell.x,cell.z) if normal.y > 0.9 and cell.y == source.height_at(cell.x,cell.z)-1 else 4
		if int(uv2[i].x) != expected:
			print("ATLAS TILE MISMATCH ",cell," normal=",normal," actual=",uv2[i].x," expected=",expected)
			return false
		for j in range(i,i+3):
			var vertex := vertices[j]+Vector3(section*16)
			var expected_uv := Vector2(vertex.x,vertex.z) if absf(normal.y)>0.9 else Vector2(vertex.z,vertex.y) if absf(normal.x)>0.9 else Vector2(vertex.x,vertex.y)
			if not uv[j].is_equal_approx(expected_uv):
				print("ATLAS UV MISMATCH ",vertex," normal=",normal," actual=",uv[j]," expected=",expected_uv)
				return false
	return true

func _capture_comparison(stream, source, section: Vector3i) -> void:
	var world := Node3D.new()
	root.add_child(world)
	var camera := Camera3D.new()
	world.add_child(camera)
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = 10
	var focus := Vector3(166,source.height_at(166,54),54)
	camera.position = focus + Vector3(10,18,10)
	camera.look_at(focus)
	camera.current = true
	var light := DirectionalLight3D.new()
	light.rotation_degrees = Vector3(-55,-35,0)
	world.add_child(light)
	var island = preload("res://scripts/world/island_archipelago.gd").new()
	world.add_child(island)
	island.terrain = source
	island._cutaway_material = preload("res://scripts/voxel/greedy_mesher.gd").material()
	var members: Array = island._build_chunk_geometry(Vector2i(160,48),source)
	for member in members: island.add_child(member)
	stream.hide()
	await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("user://island-atlas-original.png")
	island.hide()
	stream.show()
	await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("user://island-atlas-section.png")
	world.queue_free()
