extends SceneTree
const RES=preload("res://scripts/world/island_ownership_reservations.gd")
const REG=preload("res://scripts/dungeons/world_site_registry.gd")
const PROGRESS=preload("res://scripts/world/continental_progress.gd")

func _initialize() -> void:
	OS.set_environment("OUTPOST_REGIONAL_SAVES","1")
	OS.set_environment("OUTPOST_NATIVE_SECTION_COLLISION","1")
	root.set_meta("outpost_classic_restoration",true)
	root.set_meta("outpost_new_adventure",not ("resume" in OS.get_cmdline_user_args() or "full" in OS.get_cmdline_user_args() or "interrupt" in OS.get_cmdline_user_args() or "corrupt" in OS.get_cmdline_user_args()))
	call_deferred("_run")

func _run() -> void:
	var corrupt := "corrupt" in OS.get_cmdline_user_args()
	var full := "full" in OS.get_cmdline_user_args()
	var interrupt := "interrupt" in OS.get_cmdline_user_args()
	var resume := "resume" in OS.get_cmdline_user_args() or full or interrupt or corrupt
	var path := "user://recovery-v2-player.json"
	if corrupt:
		var raw: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(path))
		var rows: Array = raw.get("player_voxel_region_manifest",{}).get("pages",[])
		if rows.is_empty(): _fail("No regional page to corrupt"); return
		var row: Array = rows[0]
		var page: String = (path+".regions").path_join("%s_%s" % [row[0],row[1]]).path_join(str(row[2])+".json")
		var file := FileAccess.open(page,FileAccess.WRITE)
		if file == null: _fail("Could not corrupt isolated page"); return
		file.store_string("invalid page")
		file.close()
	var before := FileAccess.get_file_as_string(path)
	var game = load("res://scenes/main.tscn").instantiate()
	game.save_path=path
	game.get_node("Dungeons").save_path="user://recovery-v2-dungeons.json"
	root.add_child(game)
	if corrupt:
		if not game.island_recovery_invalid or is_instance_valid(game.terrain_surface) or FileAccess.get_file_as_string(path) != before:
			_fail("Invalid regional data did not preserve a closed recovery"); return
		print("OUTPOST RECOVERY V2 PASS corrupt (expected error above)")
		game.queue_free()
		await process_frame
		quit(0)
		return
	var island = game.terrain_surface.archipelago
	var mainland = game.terrain_surface.continental_world
	if resume:
		if not game.island_recovery_validated or island.recovery_areas != [Rect2i(144,48,48,48)] or not is_instance_valid(island.recovery_barrier):
			_fail("Restart did not validate and retain reservation"); return
		if mainland.stream.region_cache == null or mainland.stream.island_topology_binding.is_empty() or not mainland.stream.island_topology_current():
			_fail("Regional edit source and topology were not attached"); return
		if not mainland.island_recovery_pages_ready.has(Vector2i(144,48)) or not mainland.stream.streamer.world.voxels.edits.has("10:0:3"):
			_fail("Required regional edit page was not admitted at startup"); return
		var coverage: Array[Vector3i] = mainland.island_recovery_sections(Rect2i(144,48,48,48))
		if coverage.size() < 18 or coverage.size() > mainland.stream.MAX_VISIBLE or Vector3i(10,0,3) not in coverage:
			_fail("Recovery footprint omitted saved edit or surface sections"); return
		if interrupt:
			var count := 0
			for tick in 900:
				count=mainland.stream.publisher.residents.size()
				if count>0 and count<coverage.size(): break
				await physics_frame
			if count<=0 or count>=coverage.size() or not is_instance_valid(island.recovery_barrier):
				_fail("Could not observe partial recovery behind barrier"); return
			print("OUTPOST RECOVERY V2 PASS interrupt after ",count," sections")
			game.queue_free()
			await process_frame
			quit(0)
			return
		if full:
			for tick in 1800:
				if mainland.island_recovery_collision_complete(): break
				await physics_frame
			if not mainland.island_recovery_collision_complete() or mainland.island_recovery_coverage.size() != coverage.size() or not is_instance_valid(island.recovery_barrier):
				_fail("Complete native recovery coverage did not become ready behind barrier"); return
			if not mainland.island_recovery_coverage_current():
				_fail("Complete recovery failed fresh footprint validation"); return
			var missing_key: String = mainland._key(coverage[0])
			var saved_pin = mainland.stream.recovery_pins[missing_key]
			mainland.stream.recovery_pins.erase(missing_key)
			if mainland.island_recovery_coverage_current():
				_fail("Missing recovery pin passed fresh validation"); return
			mainland.stream.recovery_pins[missing_key] = saved_pin
			var saved_coverage = mainland.island_recovery_coverage[missing_key]
			mainland.island_recovery_coverage.erase(missing_key)
			if mainland.island_recovery_coverage_current():
				_fail("Incomplete recovery footprint passed fresh validation"); return
			mainland.island_recovery_coverage[missing_key] = saved_coverage
			if not mainland.island_recovery_coverage_current():
				_fail("Restored recovery footprint did not validate"); return
			if mainland.stream.hide_section(coverage[0]):
				_fail("Ordinary streaming evicted a pinned recovery section"); return
			print("RECOVERY FULL SECTION COUNT ",coverage.size())
			print("OUTPOST RECOVERY V2 PASS full")
			game.queue_free()
			await process_frame
			quit(0)
			return
		# Exercise the real stream while the pending barrier remains intact.
		mainland.set_physics_process(false)
		var section := Vector3i(10,0,3)
		if not mainland.stream.show_section(section,1000):
			_fail("Recovery section was not admitted"); return
		for tick in 600:
			if mainland.stream.is_physics_ready(section): break
			await physics_frame
		if not mainland.stream.is_physics_ready(section) or mainland.stream.streamer.world.voxels.voxel_at(Vector3i(160,5,60)) != 3:
			_fail("Saved regional edit was not replayed before publication"); return
		var resident: Node = mainland.stream.publisher.residents.get("10:0:3")
		var bodies := resident.find_children("*","StaticBody3D",true,false) if resident != null else []
		var visual := resident.get_node_or_null("PhysicalVisual") as MeshInstance3D if resident != null else null
		if bodies.size()!=1 or not bodies[0].get_meta("voxel_tools_collision",false) or visual == null or visual.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF:
			_fail("Native collision or shadow-casting visual missing"); return
		if mainland._home_ready(Vector3(140,2,60),Vector3(200,2,60)):
			_fail("Validated reservation was released without collision"); return
	else:
		var binding: Dictionary = island.capture_section_topology(game.get_node("Dungeons"))
		if binding.is_empty(): _fail("No validated site binding"); return
		game.island_recovery_record={"version":2,"world_seed":binding.world_seed,"site_id":binding.site_id,"cycle":binding.cycle,"layout_seed":binding.layout_seed,"generator_version":REG.GENERATOR_VERSION,"topology_digest":RES.topology_digest(binding.caves),"roads_digest":RES.roads_digest(island.terrain.planned_roads),"areas":[[144,48]]}
		var cache = mainland.stream.region_cache
		if cache == null or not cache.ensure_sections([[10,0,3]]): _fail("Could not admit edit region"); return
		if not mainland.stream.streamer.world.voxels.set_edit(Vector3i(160,5,60),3): _fail("Could not prepare saved edit"); return
		cache.mark_cell(160,60)
		mainland.pending_teleport=Vector3.INF
		var wrote: bool = game._save(false)
		var saved: Dictionary = PROGRESS.load_progress(path,false)
		if not wrote or not RES.decode(saved.get("island_ownership")).ok:
			print("V2 DIAGNOSTIC wrote=",wrote," record=",game.island_recovery_record," saved=",saved.get("island_ownership"))
			_fail("Could not write isolated recovery record"); return
	print("OUTPOST RECOVERY V2 PASS ","resume" if resume else "prepare")
	game.queue_free()
	await process_frame
	quit(0)

func _fail(reason: String) -> void:
	push_error("OUTPOST RECOVERY V2 FAIL: "+reason)
	quit(1)
