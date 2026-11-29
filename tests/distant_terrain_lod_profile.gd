extends SceneTree
## Standalone CPU microbenchmark; NOT live game or Android GPU performance.
const DATA = preload("res://scripts/world/expansion_terrain_data.gd")
const LOD = preload("res://scripts/world/distant_terrain_lod.gd")

func _initialize() -> void:
	call_deferred("_run")

func _profile(vegetation: bool) -> bool:
	var lod := LOD.new()
	root.add_child(lod)
	lod.configure(64012,DATA.OUTPOST_PROFILE,vegetation,true)
	var samples: Array[int] = []
	var excluded: Array[Vector2i] = []
	var ready: Array[Vector2i] = []
	# Load, walk across several tile boundaries, reverse, then teleport.
	for center: Vector2i in [Vector2i(-9,32),Vector2i(-8,32),Vector2i(-7,32),Vector2i(-8,32),Vector2i(-9,32),Vector2i(43,-44)]:
		excluded.clear()
		ready.clear()
		for z in range(-1,2):
			for x in range(-1,2):
				excluded.append(center+Vector2i(x,z))
		ready.assign(excluded)
		var focus := Vector3(center.x*16+0.5,10,center.y*16+0.5)
		for i in range(LOD.MAX_TILES):
			var start := Time.get_ticks_usec()
			lod.tick(focus,excluded,true,true,{},ready)
			samples.append(Time.get_ticks_usec()-start)
			await process_frame
		if lod.pending_count()!=0 or lod.wanted_count()!=lod.visible_cells().size() or int(lod.stats().cache_entries)>LOD.CACHE_LIMIT:
			push_error("Profile workload did not settle")
			lod.queue_free()
			return false
	samples.sort()
	var result := lod.stats()
	result["vegetation"]=vegetation
	result["tick_p50_usec"]=samples[floori((samples.size()-1)*0.50)]
	result["tick_p95_usec"]=samples[floori((samples.size()-1)*0.95)]
	result["tick_worst_usec"]=samples.back()
	result["samples"]=samples.size()
	print("LOD_PROFILE ",JSON.stringify(result))
	lod.clear()
	lod.queue_free()
	await process_frame
	return true

func _run() -> void:
	var terrain_ok: bool = await _profile(false)
	var trees_ok: bool = await _profile(true)
	quit(0 if terrain_ok and trees_ok else 1)
