extends SceneTree
const STORE = preload("res://scripts/world/voxel_section_store.gd")
const MESHER = preload("res://scripts/world/voxel_section_mesher.gd")
const PUBLISH = preload("res://scripts/world/voxel_section_publication.gd")
const NAV = preload("res://scripts/world/voxel_section_navigation.gd")
var failures := 0

func check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		push_error(message)

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var store := STORE.new()
	store.set_generated_uniform(Vector3i.ZERO,STORE.AIR)
	for z in range(1,7):
		for x in range(1,7): store.set_edit(Vector3i(x,0,z),1)
	for z in range(1,6):
		if z == 2: continue
		store.set_edit(Vector3i(3,1,z),3)
		store.set_edit(Vector3i(3,2,z),3)
	var nav := NAV.new()
	var start := Vector3i(2,1,2)
	var end := Vector3i(4,1,2)
	var path := nav.route(store,start,end)
	check(not path.is_empty() and path.has(Vector3i(3,1,2)),"Path should use the nearby opening")
	var alternate := nav.route(store,start,end,func(cell: Vector3i) -> bool: return cell != Vector3i(3,1,2))
	check(not alternate.is_empty() and alternate.has(Vector3i(3,1,6)),"Constrained route must find the wider alternative")
	check(not nav.walkable(store,Vector3i(16,1,2)),"Unloaded sections must not be walkable")
	var publisher := PUBLISH.new()
	root.add_child(publisher)
	var key := STORE.section_key(0,0,0)
	publisher.set_revision(key,1)
	var data := MESHER.new().build_data(store,Vector3i.ZERO)
	check(publisher.publish(data,1),"Section mesh and collision publication failed")
	await physics_frame
	await physics_frame
	var query := PhysicsRayQueryParameters3D.create(Vector3(2.5,5,2.5),Vector3(2.5,-1,2.5),1)
	var hit := root.world_3d.direct_space_state.intersect_ray(query)
	check(not hit.is_empty() and absf(hit.position.y-1.0)<0.01,"Published floor collider does not match visible floor")
	var previous: Node3D = publisher.residents[key]
	publisher.set_revision(key,2)
	check(not publisher.publish_batch([{"data":data,"revision":2},{"data":data,"revision":2}]) and publisher.residents[key]==previous,"Duplicate batch changed residents")
	check(publisher.rejected_groups==1 and publisher.publish_groups==1,"Publication counters")
	check(not publisher.publish(data,1) and publisher.residents[key] == previous,"Stale mesh replaced the active revision")
	store.set_edit(Vector3i(2,0,2),STORE.AIR)
	var updated := MESHER.new().build_data(store,Vector3i.ZERO)
	check(publisher.publish(updated,2),"Updated section failed publication")
	check(publisher.published_sections==2 and publisher.rejected_groups==2,"Group counts after update")
	await physics_frame
	await physics_frame
	hit = root.world_3d.direct_space_state.intersect_ray(query)
	check(hit.is_empty() and not nav.walkable(store,start),"Removed floor still has collision or is navigable")
	publisher.set_retained([key])
	check(not publisher.unload(key) and publisher.residents.has(key),"Occupied section was unloaded")
	publisher.set_retained([])
	check(publisher.unload(key),"Released section failed to unload")
	publisher.queue_free()
	await process_frame
	print("VOXEL SECTION PUBLICATION RESULT: %d failures" % failures)
	quit(0 if failures==0 else 1)
