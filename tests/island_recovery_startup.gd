extends SceneTree
const PROGRESS = preload("res://scripts/world/continental_progress.gd")
const RESERVATIONS = preload("res://scripts/world/island_ownership_reservations.gd")

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var resuming := "resume" in OS.get_cmdline_user_args()
	var invalid := "invalid" in OS.get_cmdline_user_args()
	var fallback := "fallback" in OS.get_cmdline_user_args()
	var reserved := "reserved" in OS.get_cmdline_user_args() or resuming
	var marker := {"version":1,"world_seed":64012,"areas":[[144,48]]}
	if not RESERVATIONS.decode(marker).ok or RESERVATIONS.decode({"version":1,"world_seed":64012,"areas":[[0,0]]}).ok or RESERVATIONS.decode({"version":1,"world_seed":64012,"areas":[[144.5,48]]}).ok:
		_fail("Reservation validation failed"); return
	var path := "user://recovery-persistent.json" if reserved else "user://recovery-startup-%d.json" % Time.get_ticks_usec()
	var checkpoint := {"version":5,"inventory":{},"player_voxel_edits":[],"placed_blocks":[]}
	if reserved: checkpoint.island_ownership=marker
	if invalid: checkpoint.island_ownership={"version":1,"world_seed":64012,"areas":[[0,0]]}
	if not resuming and not PROGRESS.save_progress(path,checkpoint,true):
		_fail("Could not write isolated regional checkpoint"); return
	if fallback:
		checkpoint.island_ownership=marker
		if not PROGRESS.save_progress(path,checkpoint,true):
			_fail("Could not write fallback fixture"); return
		var raw: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(path))
		raw.player_voxel_region_manifest.version="corrupt"
		var file := FileAccess.open(path,FileAccess.WRITE)
		file.store_string(JSON.stringify(raw))
		file.close()
	root.set_meta("outpost_classic_restoration",true)
	root.set_meta("outpost_new_adventure",false)
	var game = load("res://scenes/main.tscn").instantiate()
	game.save_path=path
	game.get_node("Dungeons").save_path="user://recovery-dungeons-%d.json" % Time.get_ticks_usec()
	var before := FileAccess.get_file_as_string(path)
	root.add_child(game)
	if invalid or fallback:
		if not game.island_recovery_invalid or is_instance_valid(game.terrain_surface) or FileAccess.get_file_as_string(path) != before:
			_fail("Invalid reservation did not fail closed"); return
		print("ISLAND RECOVERY STARTUP PASS invalid (expected error above)")
		game.queue_free()
		await process_frame
		quit(0)
		return
	if not is_instance_valid(game.terrain_surface) or not is_instance_valid(game.terrain_surface.archipelago):
		_fail("Existing checkpoint could not start"); return
	var island = game.terrain_surface.archipelago
	var mainland = game.terrain_surface.continental_world
	var area := Rect2i(144,48,48,48)
	if (area in island.recovery_areas) != reserved:
		_fail("Reservation did not match saved checkpoint"); return
	if (area in island.owned_areas) != reserved:
		_fail("Persistent owner did not match saved checkpoint"); return
	if reserved:
		# No frame or scene mutation occurs while checking separation: no real
		# barrier is released by this test or by the implementation.
		island.recovery_areas.clear()
		if not island._recovery_blocks_chunk(Vector2i(144,48)):
			_fail("Clearing pending admission would regenerate owned terrain"); return
		var population_key := Vector2i(144,48)
		island._build_chunk(population_key)
		if not island._loaded.has(population_key) or not island._build_chunk_geometry(population_key,island.terrain).is_empty():
			_fail("Owned chunk failed to stream population independently of legacy terrain"); return
		if mainland._home_ready(Vector3(150,2,60),Vector3(152,2,60)):
			_fail("Population was mistaken for recovered collision"); return
		var first_members: Array = island._loaded[population_key].duplicate()
		island._build_chunk(population_key)
		if island._loaded[population_key] != first_members:
			_fail("Repeated owned chunk publication duplicated its members"); return
		island._unload(population_key)
		if island._loaded.has(population_key):
			_fail("Owned population stayed registered after stream-out"); return
		island._build_chunk(population_key)
		if not island._loaded.has(population_key):
			_fail("Owned population did not stream back in"); return
		island._unload(population_key)
		island.recovery_areas.append(area)
		island._queue_near(Vector3(160,0,64))
		for key: Vector2i in island._pending:
			if area.intersects(Rect2i(key,Vector2i(12,12))):
				_fail("Reserved legacy chunk was scheduled"); return
		island._build_chunk(Vector2i(144,48))
		if island._loaded.has(Vector2i(144,48)) or not island._build_chunk_geometry(Vector2i(144,48),island.terrain).is_empty():
			_fail("Reserved legacy terrain was generated"); return
		if mainland._home_ready(Vector3(140,2,60),Vector3(200,2,60)) or mainland._home_ready(Vector3(150,2,60),Vector3(150,2,60)):
			_fail("Pending area allowed actor motion"); return
		await physics_frame
		await physics_frame
		var ray := PhysicsRayQueryParameters3D.create(Vector3(142,3,60),Vector3(146,3,60),1)
		var hit := root.world_3d.direct_space_state.intersect_ray(ray)
		if hit.is_empty() or hit.collider != island.recovery_barrier:
			_fail("Pending area has no physical admission barrier"); return
		if not RESERVATIONS.decode(game.island_recovery_record).ok or game.island_recovery_record.get("areas",[]) != [[144.0,48.0]]:
			_fail("Ownership record not retained for checkpoint"); return
		var saved_arrival: Vector3 = mainland.pending_teleport
		mainland.pending_teleport = Vector3.INF
		var npc := CharacterBody3D.new()
		game.add_child(npc)
		npc.global_position = Vector3(150,2,60)
		if mainland.admit_npc(npc,Vector3.ZERO):
			_fail("Pending area admitted NPC"); return
		npc.queue_free()
		if not game._save(false) or not RESERVATIONS.decode(PROGRESS.load_progress(path,false).get("island_ownership")).ok:
			_fail("Saving discarded ownership reservations"); return
		mainland.pending_teleport = saved_arrival
	print("ISLAND RECOVERY STARTUP PASS ","reserved" if reserved else "legacy")
	game.queue_free()
	await process_frame
	quit(0)

func _fail(message: String) -> void:
	push_error("ISLAND RECOVERY STARTUP FAIL: "+message)
	quit(1)
