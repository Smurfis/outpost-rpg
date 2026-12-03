extends SceneTree
const STREAM = preload("res://scripts/world/voxel_physical_stream.gd")
const STORE = preload("res://scripts/world/voxel_section_store.gd")
var failures := 0

func check(ok: bool,message: String) -> void:
	if not ok:
		failures += 1
		push_error(message)

func _initialize() -> void:
	call_deferred("_run")

func _wait_ready(stream,section: Vector3i) -> bool:
	for i in 300:
		if stream.is_published(section): return true
		await create_timer(0.05).timeout
	return false

func _run() -> void:
	var stream := STREAM.new()
	root.add_child(stream)
	var save_path := "user://physical-section-%d.json" % Time.get_ticks_usec()
	check(stream.configure(64012,save_path),"Fresh isolated journal configuration failed")
	var guard_calls := [0]
	var guard := func(_cell:Vector3i,_material:int) -> bool:
		guard_calls[0] += 1
		return true
	check(not stream.request_edits([{"position":Vector3i(100000,0,100000),"material":1}],guard) and guard_calls[0]==0,
		"Unloaded terrain was treated as air or passed to the edit guard")
	var h: int = stream.streamer.world.terrain.column(4,4).height
	var section := Vector3i(0,(h-1)>>4,0)
	var key := STORE.section_key(section.x,section.y,section.z)
	check(stream.show_section(section),"Section request rejected")
	check(not stream.set_actor_sections([section]),"Actor entered unpublished terrain")
	check(await _wait_ready(stream,section),"Section did not stream within 15 seconds")
	if not stream.is_published(section):
		stream.queue_free()
		await process_frame
		quit(1)
		return
	check(stream.set_actor_sections([section]),"Published section could not be retained")
	if OS.get_environment("OUTPOST_REQUIRE_NATIVE")=="1": check(stream.native_jobs>0 and stream.native_packed_jobs==stream.native_jobs and stream.gdscript_jobs==0,"Native direct worker path not used")
	if OS.get_environment("OUTPOST_REQUIRE_FALLBACK")=="1" or OS.get_environment("OUTPOST_REQUIRE_GDSCRIPT")=="1": check(stream.native_jobs==0 and stream.gdscript_jobs>0,"GDScript fallback worker path not used")
	check(stream.max_occupancy_usec>0 and stream.max_greedy_usec>0,"Worker stage timings missing")
	if OS.get_environment("OUTPOST_PACKED_MESH")=="1": check(stream.max_array_usec>0,"Packed stage timing missing")
	if OS.get_environment("OUTPOST_SECTION_VISIBILITY")=="1":
		var resident: Node3D=stream.publisher.residents[key]
		check(resident.has_meta("physical_visibility"),"Live worker visibility metadata missing")
	if OS.get_environment("OUTPOST_VERTEX_COMPRESSION")=="1":
		var resident: Node3D=stream.publisher.residents[key]
		var visual:=resident.get_node("PhysicalVisual") as MeshInstance3D
		check((visual.mesh.surface_get_format(0)&Mesh.ARRAY_FLAG_COMPRESS_ATTRIBUTES)!=0,"Live worker compressed visual missing")
		check(bool(stream.publisher.material.get_shader_parameter("section_grid_snap")),"Grid snap flag missing")
	if OS.get_environment("OUTPOST_LOW_COST_TERRAIN")=="1":
		check(is_zero_approx(float(stream.publisher.material.get_shader_parameter("grain_strength"))),"Low-cost material flag ignored")
	check(not stream.hide_section(section),"Actor's active section was unloaded")
	await physics_frame
	await physics_frame
	var query := PhysicsRayQueryParameters3D.create(Vector3(4.5,h+5,4.5),Vector3(4.5,h-1.5,4.5),1)
	var hit := root.world_3d.direct_space_state.intersect_ray(query)
	check(not hit.is_empty() and absf(hit.position.y-float(h))<0.01,"Streamed collision does not match generated surface")
	var old_revision: int = stream.versions[key]
	stream.streamer.world.set_edit(Vector3i(4,h-1,4),STORE.AIR)
	await physics_frame
	check(await _wait_ready(stream,section),"Edited section did not republish")
	check(int(stream.versions[key]) > old_revision,"Terrain edit did not advance revision")
	await physics_frame
	await physics_frame
	hit = root.world_3d.direct_space_state.intersect_ray(query)
	check(hit.is_empty() or hit.position.y<float(h)-0.5,"Old floor collider remained after edit")
	# Change the same voxel while an older snapshot is being meshed. A late
	# worker result must not restore obsolete collision.
	stream.streamer.world.set_edit(Vector3i(4,h-1,4),1)
	await physics_frame
	await physics_frame
	stream.streamer.world.set_edit(Vector3i(4,h-1,4),STORE.AIR)
	await physics_frame
	check(await _wait_ready(stream,section),"Latest edit failed after an in-flight update")
	await physics_frame
	await physics_frame
	hit = root.world_3d.direct_space_state.intersect_ray(query)
	check(hit.is_empty() or hit.position.y<float(h)-0.5,"An outdated mesh restored obsolete collision")
	var edit_position := Vector3i(4,h-1,4)
	check(not stream.request_edit(edit_position,1),"An occupied section accepted a staged edit")
	check(stream.set_actor_sections([]),"Could not release actor retention")
	check(stream.request_edit(edit_position,1),"Safe interior staged edit was rejected")
	check(not stream.save_edits(),"In-flight edit was saved before publication")
	check(stream.streamer.world.voxels.voxel_at(edit_position)==STORE.AIR,"Staged edit changed occupancy before publication")
	check(not stream.set_actor_sections([section]),"Actor entered while staged edit was pending")
	check(await _wait_ready(stream,section),"Staged edit did not publish")
	await physics_frame
	await physics_frame
	hit = root.world_3d.direct_space_state.intersect_ray(query)
	check(stream.streamer.world.voxels.voxel_at(edit_position)==1 and not hit.is_empty() and absf(hit.position.y-float(h))<0.01,"Staged occupancy and collision did not agree after commit")
	var boundary := Vector3i(0,h-1,4)
	check(not stream.request_edit(boundary,0),"Unsafe cross-section edit was accepted")
	check(stream.request_edit(edit_position,STORE.AIR),"Persistent removal was rejected")
	check(await _wait_ready(stream,section),"Persistent removal did not publish")
	check(stream.journal_dirty and stream.save_edits() and not stream.journal_dirty,"Published edit was not saved")
	# Two adjacent surface cells at the X section seam. The neighbouring
	# section is required even for a one-cell edit at the boundary.
	var left := Vector3i(15,h-1,4)
	var right := Vector3i(16,h-1,4)
	var adjacent := STORE.section_of(right)
	check(stream.show_section(adjacent),"Neighbour request rejected")
	check(await _wait_ready(stream,adjacent),"Neighbour did not publish")
	var rows := [{"position":left,"material":STORE.AIR},{"position":right,"material":STORE.AIR}]
	var before_left: int = stream.streamer.world.voxels.voxel_at(left)
	var before_right: int = stream.streamer.world.voxels.voxel_at(right)
	check(before_left!=STORE.AIR and before_right!=STORE.AIR,"Seam fixture does not contain solid floor")
	check(stream.set_actor_sections([adjacent]),"Could not retain neighbouring actor")
	check(not stream.request_edits(rows),"Transaction accepted occupied neighbour")
	check(stream.set_actor_sections([]),"Could not release neighbouring actor")
	check(not stream.request_edits([rows[0],rows[0]]),"Duplicate edit was accepted")
	check(stream.request_edits(rows),"Cross-section transaction was rejected")
	check(not stream.hide_section(adjacent),"Staged neighbour unloaded")
	check(not stream.save_edits(),"Pending group was saved")
	check(not stream.set_actor_sections([adjacent]),"Actor entered staged neighbour")
	var saw_partial := false
	for tick in 600:
		var left_now: int = stream.streamer.world.voxels.voxel_at(left)
		var right_now: int = stream.streamer.world.voxels.voxel_at(right)
		if (left_now==STORE.AIR)!=(right_now==STORE.AIR): saw_partial = true
		if stream.is_published(section) and stream.is_published(adjacent): break
		await physics_frame
	check(not saw_partial,"Cross-section occupancy committed partially")
	check(stream.is_published(section) and stream.is_published(adjacent),"Cross-section transaction did not finish")
	check(stream.streamer.world.voxels.voxel_at(left)==STORE.AIR and stream.streamer.world.voxels.voxel_at(right)==STORE.AIR,"Cross-section occupancy not committed")
	await physics_frame
	await physics_frame
	for block: Vector3i in [left,right]:
		var ray := PhysicsRayQueryParameters3D.create(Vector3(block.x+0.5,h+2,block.z+0.5),Vector3(block.x+0.5,h-1.5,block.z+0.5),1)
		var seam_hit := root.world_3d.direct_space_state.intersect_ray(ray)
		check(seam_hit.is_empty() or seam_hit.position.y<float(h)-0.5,"Stale collision at edited seam")
	check(stream.save_edits(),"Committed seam did not save")
	var saved := FileAccess.get_file_as_string(save_path)
	check(stream.hide_section(section),"Released section did not unload")
	print("NATIVE STREAM WORKER native=%d gdscript=%d occupancy_ms=%.3f greedy_ms=%.3f arrays_ms=%.3f" % [stream.native_jobs,stream.gdscript_jobs,stream.max_occupancy_usec/1000.0,stream.max_greedy_usec/1000.0,stream.max_array_usec/1000.0])
	print("VOXEL PHYSICAL STREAM max worker mesh ms: %.2f | main-thread publication ms: %.2f" % [stream.max_mesh_usec/1000.0,stream.max_publication_usec/1000.0])
	stream.queue_free()
	await process_frame
	var restored := STREAM.new()
	root.add_child(restored)
	check(restored.configure(64012,save_path),"Saved journal did not load")
	check(restored.show_section(section),"Reloaded section request failed")
	check(restored.show_section(adjacent),"Reloaded neighbour request failed")
	check(await _wait_ready(restored,adjacent),"Reloaded neighbour did not publish")
	check(restored.streamer.world.voxels.voxel_at(left)==STORE.AIR and restored.streamer.world.voxels.voxel_at(right)==STORE.AIR,"Reloaded seam lost committed edits")
	check(await _wait_ready(restored,section),"Reloaded section did not publish")
	await physics_frame
	await physics_frame
	hit = root.world_3d.direct_space_state.intersect_ray(query)
	check(restored.streamer.world.voxels.voxel_at(edit_position)==STORE.AIR and (hit.is_empty() or hit.position.y<float(h)-0.5),"Reloaded voxel and collision disagree")
	restored.queue_free()
	await process_frame
	var wrong_world := STREAM.new()
	root.add_child(wrong_world)
	check(not wrong_world.configure(64013,save_path),"Wrong world identity was accepted")
	check(FileAccess.get_file_as_string(save_path)==saved,"Wrong-world load modified the journal")
	wrong_world.queue_free()
	await process_frame
	print("VOXEL PHYSICAL STREAM RESULT: %d failures" % failures)
	quit(0 if failures==0 else 1)
