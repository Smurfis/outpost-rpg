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
