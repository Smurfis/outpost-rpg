extends SceneTree
const STREAM = preload("res://scripts/world/voxel_physical_stream.gd")
const STORE = preload("res://scripts/world/voxel_section_store.gd")

func _initialize() -> void:
	call_deferred("_run")

func _ready_for(stream, section: Vector3i) -> bool:
	for tick in 600:
		if stream.is_physics_ready(section): return true
		await physics_frame
	return false

func _run() -> void:
	var path := "user://mixed-test-%d.json" % Time.get_ticks_usec()
	var bad := STREAM.new()
	if bad.configure(64013,path,STREAM.ISLAND_TEST_GENERATOR_VERSION,"",384,false,true,{},384):
		_fail("Mixed world accepted island-only identity"); return
	bad.free()
	var stream := STREAM.new()
	root.add_child(stream)
	if not stream.configure(64013,path,STREAM.MIXED_TEST_GENERATOR_VERSION,"",384,false,true,{},384):
		_fail("Mixed fixture configuration failed"); return
	var sections := [Vector3i(23,0,0), Vector3i(24,0,0)]
	var cells := [Vector3i(383,7,8), Vector3i(384,7,8)]
	for section: Vector3i in sections:
		if not stream.show_section(section) or not await _ready_for(stream,section):
			_fail("Section not collision ready " + str(section)); return
	for cell: Vector3i in cells:
		if stream.streamer.world.voxels.voxel_at(cell) != STORE.AIR:
			_fail("Expected empty fixture cell " + str(cell)); return
		if not stream.request_edit(cell,3) or not await _ready_for(stream,STORE.section_of(cell)):
			_fail("Could not place block " + str(cell)); return
		var ray := PhysicsRayQueryParameters3D.create(Vector3(cell)+Vector3(0.5,1.5,0.5),Vector3(cell)+Vector3(0.5,0.5,0.5),1)
		if root.world_3d.direct_space_state.intersect_ray(ray).is_empty():
			_fail("Placed block missing physical collider " + str(cell)); return
	if not stream.save_edits():
		_fail("Mixed edits did not save"); return
	stream.queue_free()
	await process_frame
	var loaded := STREAM.new()
	root.add_child(loaded)
	if not loaded.configure(64013,path,STREAM.MIXED_TEST_GENERATOR_VERSION,"",384,false,true,{},384):
		_fail("Mixed edits did not reload"); return
	for section: Vector3i in sections:
		if not loaded.show_section(section) or not await _ready_for(loaded,section):
			_fail("Reloaded section unavailable"); return
	for cell: Vector3i in cells:
		var section := STORE.section_of(cell)
		if loaded.streamer.world.voxels.voxel_at(cell) != 3:
			_fail("Mixed edit missing after reload"); return
		if not loaded.request_edit(cell,STORE.AIR) or not await _ready_for(loaded,section):
			_fail("Mixed block could not be broken"); return
		if loaded.streamer.world.voxels.voxel_at(cell) != STORE.AIR:
			_fail("Broken block still occupied"); return
		var ray := PhysicsRayQueryParameters3D.create(Vector3(cell)+Vector3(0.5,1.5,0.5),Vector3(cell)+Vector3(0.5,0.5,0.5),1)
		if not root.world_3d.direct_space_state.intersect_ray(ray).is_empty():
			_fail("Broken block collider remains " + str(cell)); return
	print("ISLAND MIXED EDIT RELOAD PASS")
	loaded.queue_free()
	await process_frame
	quit(0)

func _fail(message: String) -> void:
	push_error("ISLAND MIXED EDIT RELOAD FAIL: " + message)
	quit(1)
