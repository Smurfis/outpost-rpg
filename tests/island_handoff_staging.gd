extends SceneTree
const STORE = preload("res://scripts/world/voxel_section_store.gd")
const MESHER = preload("res://scripts/world/voxel_section_mesher.gd")
const PUBLISH = preload("res://scripts/world/voxel_section_publication.gd")

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var legacy := StaticBody3D.new()
	var collider := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3.ONE
	collider.shape = shape
	collider.position = Vector3(2.5,0.5,2.5)
	legacy.add_child(collider)
	root.add_child(legacy)
	var publisher := PUBLISH.new()
	root.add_child(publisher)
	var store := STORE.new()
	store.set_generated_uniform(Vector3i.ZERO,STORE.AIR)
	store.set_edit(Vector3i(2,1,2),3)
	var key := STORE.section_key(0,0,0)
	publisher.set_revision(key,1)
	var data := MESHER.new().build_data(store,Vector3i.ZERO)
	var candidate: Dictionary = publisher.prepare_owner_handoff([{"data":data,"revision":1}])
	if candidate.is_empty() or candidate[key].node.is_inside_tree() or not publisher.residents.is_empty():
		_fail("Preparation published a replacement"); return
	await physics_frame
	await physics_frame
	var ray := PhysicsRayQueryParameters3D.create(Vector3(2.5,4,2.5),Vector3(2.5,-1,2.5),1)
	var before := root.world_3d.direct_space_state.intersect_ray(ray)
	if before.is_empty() or not is_equal_approx(before.position.y,1.0):
		_fail("Legacy collision changed during preparation"); return
	if publisher.commit_owner_handoff(candidate,[legacy],func() -> bool: return false) or not legacy.is_inside_tree():
		_fail("Unsafe handoff changed legacy ownership"); return
	publisher.set_revision(key,2)
	if publisher.commit_owner_handoff(candidate,[legacy],func() -> bool: return true) or not legacy.is_inside_tree():
		_fail("Stale handoff changed legacy ownership"); return
	publisher.set_revision(key,1)
	if not publisher.commit_owner_handoff(candidate,[legacy],func() -> bool: return true) or legacy.is_inside_tree() or not publisher.residents.has(key):
		_fail("Valid handoff failed"); return
	await physics_frame
	await physics_frame
	var after := root.world_3d.direct_space_state.intersect_ray(ray)
	if after.is_empty() or not is_equal_approx(after.position.y,2.0):
		_fail("Replacement collision did not take ownership"); return
	print("ISLAND HANDOFF STAGING PASS")
	publisher.queue_free()
	await process_frame
	quit(0)

func _fail(message: String) -> void:
	push_error("ISLAND HANDOFF STAGING FAIL: " + message)
	quit(1)
