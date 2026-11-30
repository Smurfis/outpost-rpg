extends SceneTree
const LOD=preload("res://scripts/world/distant_terrain_lod.gd")
const DATA=preload("res://scripts/world/expansion_terrain_data.gd")
var failures:=0
func _initialize() -> void:
	call_deferred("_run")
func check(ok: bool,msg: String) -> void:
	if not ok:
		failures+=1
		push_error(msg)
func settle(lod: Node,at: Vector3,excluded: Array[Vector2i]) -> bool:
	var deadline:=Time.get_ticks_msec()+20000
	while Time.get_ticks_msec()<deadline:
		lod.tick(at,excluded)
		if lod.pending_count()==0: return true
		await create_timer(0.001).timeout
	return false
func _run() -> void:
	var lod:=LOD.new()
	var baseline:=LOD.new()
	root.add_child(lod)
	root.add_child(baseline)
	check(lod.configure(64012,DATA.OUTPOST_PROFILE,true,true,true,true),"Async configure")
	check(lod.stats().async_enabled,"Worker unavailable")
	check(baseline.configure(64012,DATA.OUTPOST_PROFILE,true,true,true),"Baseline configure")
	lod.set_visual_radius(3)
	baseline.set_visual_radius(3)
	var at:=Vector3(-135.5,10,512.5)
	var excluded: Array[Vector2i]=[]
	lod.tick(at,excluded)
	check(lod.visible_cells().is_empty() and lod.stats().async_busy,"Dispatch must not publish")
	var first: Vector2i=lod._job.get("cell",Vector2i(99999,99999))
	# Worker may already have consumed _job; derive first sorted cell
	# from the identical synchronous planner instead.
	baseline.tick(at,excluded)
	first=baseline.visible_cells().keys()[0]
	excluded.append(first)
	lod.retire_column(first)
	for i in 4:
		lod.tick(at,excluded,true,false)
		await process_frame
	check(lod.visible_cells().is_empty(),"Publication while paused")
	check(await settle(lod,at,excluded),"Async settle")
	check(not lod.visible_cells().has(first) and lod.stats().async_discarded>=1,"Stale ownership result published")
	baseline.retire_column(first)
	for i in 112: baseline.tick(at,excluded)
	check(lod.visible_cells()==baseline.visible_cells(),"Async coverage parity")
	for cell: Vector2i in lod.visible_cells():
		check(lod._nodes[cell].mesh.surface_get_arrays(0)==baseline._nodes[cell].mesh.surface_get_arrays(0),"Async exact mesh parity")
	var stats:=lod.stats()
	check(stats.async_completed==39 and stats.worker_peak_usec>0 and stats.publish_peak_usec>0,"Async diagnostics")
	# Dispatch a different ring then clear immediately. Late work cannot
	# publish while underground or across a new world focus.
	lod.tick(Vector3(700,10,-700),[])
	lod.clear()
	for i in 4:
		lod.tick(at,[],false)
		await process_frame
	check(lod.visible_cells().is_empty(),"Inactive stale publication")
	check(await settle(lod,at,excluded),"Post-clear recovery")
	check(lod.visible_cells()==baseline.visible_cells(),"Post-clear coverage")
	print("LOD ASYNC RESULT: %d failures | %s" % [failures,str(stats)])
	lod.queue_free()
	baseline.queue_free()
	await process_frame
	quit(1 if failures else 0)
