extends SceneTree
const STREAM = preload("res://scripts/world/voxel_physical_stream.gd")
const STORE = preload("res://scripts/world/voxel_section_store.gd")
const BASE_STREAM = preload("res://scripts/world/voxel_section_streamer.gd")
var failures := 0
var max_pending := 0
var max_ready := 0
var max_resident := 0
var max_bytes := 0
var max_static_bytes := 0.0
var intervals: Array[float] = []

func check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		push_error(message)

func _initialize() -> void:
	call_deferred("_run")

func observe(stream) -> void:
	var stats: Dictionary = stream.streamer.counts()
	max_pending = maxi(max_pending,int(stats.pending))
	max_ready = maxi(max_ready,int(stats.ready))
	max_resident = maxi(max_resident,int(stats.resident))
	max_bytes = maxi(max_bytes,int(stats.estimated_bytes))
	max_static_bytes = maxf(max_static_bytes,Performance.get_monitor(Performance.MEMORY_STATIC))

func wait_ready(stream,section: Vector3i) -> bool:
	var deadline := Time.get_ticks_msec()+15000
	while Time.get_ticks_msec()<deadline:
		observe(stream)
		if stream.is_published(section): return true
		var start := Time.get_ticks_usec()
		await physics_frame
		intervals.append(float(Time.get_ticks_usec()-start)/1000.0)
	return false

func _run() -> void:
	var stream := STREAM.new()
	root.add_child(stream)
	stream.configure(64012)
	stream.streamer.resident_limit = 32
	var height: int = stream.streamer.world.terrain.column(4,4).height
	var current := Vector3i(0,(height-1)>>4,0)
	check(stream.show_section(current,100),"Initial section request failed")
	check(not stream.set_actor_sections([current]),"Unpublished terrain accepted actor")
	check(await wait_ready(stream,current),"Initial section timed out")
	check(stream.set_actor_sections([current]),"Initial actor retention failed")
	var staged_edits := 0
	for i in range(1,17):
		var x := i*16+4
		var y: int = stream.streamer.world.terrain.column(x,4).height
		var next := Vector3i(i,(y-1)>>4,0)
		check(stream.show_section(next,100),"Destination request failed")
		check(not stream.set_actor_sections([next]),"Actor entered a section before collision was ready")
		check(not stream.hide_section(current),"Occupied source was unloaded")
		check(await wait_ready(stream,next),"Destination did not become collision ready")
		check(stream.set_actor_sections([next]),"Actor transfer rejected ready section")
		check(await wait_ready(stream,current),"Previous section did not settle")
		var block_x := (i-1)*16+4
		var block_height: int = stream.streamer.world.terrain.column(block_x,4).height
		var block := Vector3i(block_x,block_height-1,4)
		if (block.y & 15) != 0 and (block.y & 15) != 15:
			var material: int = stream.streamer.world.voxels.voxel_at(block)
			check(stream.request_edit(block,STORE.AIR),"Staged removal was rejected")
			check(await wait_ready(stream,current),"Staged removal did not settle")
			check(stream.request_edit(block,material),"Staged restoration was rejected")
			check(await wait_ready(stream,current),"Staged restoration did not settle")
			staged_edits += 2
		check(stream.hide_section(current),"Unoccupied source did not unload")
		current = next
	check(staged_edits >= 6,"Too few staged edits were exercised")
	# Saturate the visible queue, then simulate a teleport by dropping all
	# unoccupied requests. Late jobs must never recreate dropped sections.
	var temporary: Array[Vector3i] = []
	var far_x := 70*16+4
	var far_z := -90*16+4
	var far_height: int = stream.streamer.world.terrain.column(far_x,far_z).height
	var destination := Vector3i(70,(far_height-1)>>4,-90)
	check(stream.show_section(destination,1000),"Teleport destination request failed")
	for i in 30:
		var section := Vector3i(100+i,current.y,100)
		check(stream.show_section(section,-100),"Queue capacity rejected an allowed section")
		temporary.append(section)
	check(not stream.show_section(Vector3i(500,current.y,500),-100),"Visible section cap was exceeded")
	check(not stream.set_actor_sections([destination]),"Actor was transferred before teleport collision was ready")
	await physics_frame
	observe(stream)
	check(await wait_ready(stream,destination),"Prioritised teleport destination timed out")
	check(stream.set_actor_sections([destination]),"Ready teleport destination rejected actor")
	check(stream.hide_section(current),"Old teleport source remained retained")
	current = destination
	for section in temporary: check(stream.hide_section(section),"Dropped teleport section remained active")
	stream.cancel_pending_generation()
	for i in 90: await physics_frame
	check(stream.visible_sections.size()==1 and stream.versions.size()==1 and stream.publisher.revisions.size()==1,"Distant revision records were retained")
	check(stream.publisher.residents.size()==1 and stream.is_published(current),"Teleport exposed obsolete section geometry")
	check(max_pending<=BASE_STREAM.MAX_PENDING and max_ready<=BASE_STREAM.MAX_READY,"Background queues exceeded their limits")
	check(max_resident<=stream.streamer.resident_limit,"Unretained resident sections exceeded the limit")
	intervals.sort()
	var p50 := intervals[int(intervals.size()*0.5)] if not intervals.is_empty() else 0.0
	var p95 := intervals[mini(int(intervals.size()*0.95),intervals.size()-1)] if not intervals.is_empty() else 0.0
	var worst: float = intervals.back() if not intervals.is_empty() else 0.0
	print("PHYSICAL STREAM STRESS staged_edits=%d pending=%d ready=%d resident=%d voxel_bytes=%d static_peak_mib=%.2f worker_mesh_max_ms=%.2f publish_max_ms=%.2f headless_wait_p50/p95/max=%.2f/%.2f/%.2f ms" % [staged_edits,max_pending,max_ready,max_resident,max_bytes,max_static_bytes/1048576.0,stream.max_mesh_usec/1000.0,stream.max_publication_usec/1000.0,p50,p95,worst])
	stream.queue_free()
	await process_frame
	print("VOXEL PHYSICAL STREAM STRESS RESULT: %d failures" % failures)
	quit(0 if failures==0 else 1)
