extends SceneTree
const FOLIAGE = preload("res://scripts/voxel/foliage_renderer.gd")
const PICKER = preload("res://scripts/interaction/world_picker.gd")

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	for species in range(FOLIAGE.OAK,FOLIAGE.TWILIGHT+1):
		var tree := Node3D.new()
		root.add_child(tree)
		var model := FOLIAGE.tree(species)
		tree.add_child(model)
		PICKER.attach(tree,"resource")
		var area := tree.get_node("WorldPickGeometry") as Area3D
		var shape := area.get_child(0) as CollisionShape3D
		var owner_id := area.shape_find_owner(0)
		if area.shape_owner_get_owner(owner_id) != shape:
			_fail("Pick shape owner mismatch")
			return
		var arrays := model.mesh.surface_get_arrays(0)
		var uv: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
		var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX] if arrays[Mesh.ARRAY_INDEX] != null else PackedInt32Array()
		var faces := model.mesh.get_faces().size()/3
		var centers: PackedFloat32Array = arrays[Mesh.ARRAY_CUSTOM0]
		var extents: PackedFloat32Array = arrays[Mesh.ARRAY_CUSTOM1]
		if centers.size() != uv.size()*3 or extents.size() != uv.size()*3:
			_fail("Missing whole-block attributes")
			return
		var bark := 0
		var leaves := 0
		var first_leaf := -1
		for face in faces:
			var vertex := indices[face*3] if not indices.is_empty() else face*3
			var tile := floori(uv[vertex].x*80.0/20.0)+4*floori(uv[vertex].y*60.0/20.0)
			var expected := tile >= 4 and tile <= 10
			if FOLIAGE.is_leaf_pick(area,{"shape":0,"face_index":face}) != expected:
				_fail("Incorrect bark/leaf classification for species %d face %d" % [species,face])
				return
			if expected:
				leaves+=1
				if first_leaf < 0: first_leaf=face
			else: bark+=1
		if bark == 0 or leaves == 0 or FOLIAGE.is_leaf_pick(area,{"shape":0,"face_index":-1}):
			_fail("Tree is missing bark or foliage, or unknown faces were hidden")
			return
		var vertex := indices[first_leaf*3] if not indices.is_empty() else first_leaf*3
		var center := Vector3(centers[vertex*3], centers[vertex*3+1], centers[vertex*3+2])
		var half := Vector3(extents[vertex*3], extents[vertex*3+1], extents[vertex*3+2])
		var ray := Vector3(0,20,26).normalized()
		FOLIAGE.update_peer(Vector3.ZERO,ray*32,ray,true)
		tree.position = ray*4.0-center
		for face in range(first_leaf,first_leaf+12):
			if not FOLIAGE.peer_hides_leaf_hit(area,{"shape":0,"face_index":face}):
				_fail("Foreground cuboid did not hide every face")
				return
		tree.position = -center + Vector3(0,-half.y,0)
		if FOLIAGE.peer_hides_leaf_hit(area,{"shape":0,"face_index":first_leaf}):
			_fail("Supporting foliage was hidden")
			return
		tree.position = Vector3(20,0,0)
		if FOLIAGE.peer_hides_leaf_hit(area,{"shape":0,"face_index":first_leaf}):
			_fail("Unobstructing foliage was hidden")
			return
		tree.position = -ray*4.0-center
		if FOLIAGE.peer_hides_leaf_hit(area,{"shape":0,"face_index":first_leaf}):
			_fail("Rear foliage was hidden")
			return
		tree.position = ray*4.0-center
		FOLIAGE.update_peer(Vector3.ZERO,ray*32,ray,false)
		if FOLIAGE.peer_hides_leaf_hit(area,{"shape":0,"face_index":first_leaf}):
			_fail("Disabled visibility still hides foliage")
			return
		tree.queue_free()
		await process_frame
	FOLIAGE.update_peer(Vector3.ZERO,Vector3.ZERO,Vector3.BACK,false)
	if OS.get_environment("OUTPOST_CAPTURE_FOLIAGE")=="1" and DisplayServer.get_name()!="headless":
		if not await _capture(): return
	print("FOLIAGE OCCLUSION PASS")
	quit(0)

func _capture() -> bool:
	var world := Node3D.new()
	root.add_child(world)
	var camera := Camera3D.new()
	world.add_child(camera)
	camera.projection=Camera3D.PROJECTION_ORTHOGONAL
	camera.size=8.0
	camera.position=Vector3(0,10,13)
	camera.look_at(Vector3(0,1,0))
	camera.current=true
	var light := DirectionalLight3D.new()
	light.rotation_degrees=Vector3(-55,-35,0)
	world.add_child(light)
	var tree := FOLIAGE.tree(FOLIAGE.OAK)
	tree.position=Vector3(0,0,2)
	tree.material_override=FOLIAGE.peer_material()
	world.add_child(tree)
	var hero := MeshInstance3D.new()
	var mesh := CapsuleMesh.new()
	mesh.radius=0.38
	mesh.height=1.75
	hero.mesh=mesh
	hero.position.y=0.875
	var material:=StandardMaterial3D.new()
	material.albedo_color=Color("a45222")
	hero.material_override=material
	world.add_child(hero)
	for enabled in [false,true]:
		FOLIAGE.update_peer(Vector3.ZERO,camera.global_position,camera.global_basis.z,enabled)
		await process_frame
		await RenderingServer.frame_post_draw
		var suffix := "visible" if enabled else "intact"
		if root.get_texture().get_image().save_png("user://foliage-"+suffix+".png") != OK:
			_fail("Capture failed")
			return false
	world.queue_free()
	return true

func _fail(message: String) -> void:
	push_error("FOLIAGE OCCLUSION FAIL: "+message)
	quit(1)
