extends SceneTree
const STREAM = preload("res://scripts/world/voxel_physical_stream.gd")

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var stream := STREAM.new()
	root.add_child(stream)
	if not stream.configure(64013,"",1,"",384,false,true,{},384):
		_fail("Mixed stream unavailable"); return
	var legacy := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size=Vector3.ONE
	shape.shape=box
	shape.position=Vector3(164.5,20.5,52.5)
	legacy.add_child(shape)
	root.add_child(legacy)
	var section := Vector3i(10,0,3)
	if not stream.stage_owner_handoff([section]):
		_fail("Could not start staged section"); return
	for tick in 600:
		if stream.owner_handoff_ready(): break
		await physics_frame
	if not stream.owner_handoff_ready() or stream.is_published(section):
		_fail("Replacement published before handoff"); return
	var ray := PhysicsRayQueryParameters3D.create(Vector3(164.5,22,52.5),Vector3(164.5,20,52.5),1)
	var old_hit := root.world_3d.direct_space_state.intersect_ray(ray)
	if old_hit.is_empty() or old_hit.collider != legacy:
		_fail("Legacy collider not retained while staged"); return
	if stream.commit_owner_handoff([legacy],func() -> bool: return false) or not legacy.is_inside_tree():
		_fail("Failed guard retired legacy collider"); return
	if not stream.commit_owner_handoff([legacy],func() -> bool: return true) or legacy.is_inside_tree():
		_fail("Valid owner swap failed"); return
	await physics_frame
	await physics_frame
	if not stream.is_physics_ready(section) or not root.world_3d.direct_space_state.intersect_ray(ray).is_empty():
		_fail("Old collider remained or replacement is unready"); return
	var floor_ray := PhysicsRayQueryParameters3D.create(Vector3(164.5,16,52.5),Vector3(164.5,-1,52.5),1)
	if root.world_3d.direct_space_state.intersect_ray(floor_ray).is_empty():
		_fail("Replacement island collision missing"); return
	var other := Vector3i(11,0,3)
	if not stream.stage_owner_handoff([other]):
		_fail("Could not stage rollback fixture"); return
	for tick in 600:
		if stream.owner_handoff_ready(): break
		await physics_frame
	if not stream.owner_handoff_ready():
		_fail("Rollback fixture did not prepare"); return
	stream.cancel_pending_generation()
	if not stream.owner_handoff.is_empty() or stream.visible_sections.has("11:0:3") or not stream.is_physics_ready(section):
		_fail("Cancellation changed existing owner or retained candidate"); return
	print("ISLAND STREAM HANDOFF PASS")
	stream.queue_free()
	await process_frame
	quit(0)

func _fail(message: String) -> void:
	push_error("ISLAND STREAM HANDOFF FAIL: " + message)
	quit(1)
