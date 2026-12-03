extends SceneTree
const ISLAND = preload("res://scripts/world/island_archipelago.gd")
const MINE = preload("res://scripts/world/physical_mineshaft.gd")
const REGISTRY = preload("res://scripts/dungeons/world_site_registry.gd")
const STREAM = preload("res://scripts/world/voxel_physical_stream.gd")

class Manager:
	extends Node
	var world_site_save_valid := true
	var world_sites = REGISTRY.new()

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	root.set_meta("outpost_classic_restoration",true)
	var island := ISLAND.new()
	root.add_child(island)
	island.setup(64013,false)
	var manager := Manager.new()
	root.add_child(manager)
	var id := "fractal_physical_goblin_mine_1_64013"
	if not manager.world_sites.register_site(id,64013,Vector3i(island.terrain.caves.entrances[0]),["island_0_0"],REGISTRY.MINE):
		_fail("Cannot register fixture mine"); return
	var mine := MINE.new()
	if not mine.configure(island,manager.world_sites.sites[id]):
		_fail("Cannot construct fixture mine"); return
	island.mine = mine
	var binding: Dictionary = island.capture_section_topology(manager)
	if binding.is_empty() or not island.section_topology_current(binding,manager):
		_fail("Validated mine was not captured"); return
	var stream := STREAM.new()
	root.add_child(stream)
	var invalid := binding.duplicate(true)
	invalid.caves.floors.clear()
	if not stream.configure(64013,"",1,"",384,false,true,{},384) or stream.bind_island_topology(invalid,island.section_topology_current.bind(manager),island.section_topology_matches_data.bind(manager)):
		_fail("Changed cave contents were accepted"); return
	if not stream.bind_island_topology(binding,island.section_topology_current.bind(manager),island.section_topology_matches_data.bind(manager)):
		_fail("Cannot bind validated snapshot"); return
	var section := Vector3i(10,0,3)
	if not stream.show_section(section):
		_fail("Bound stream refused section"); return
	for tick in 600:
		if stream.is_physics_ready(section): break
		await physics_frame
	if not stream.is_physics_ready(section):
		_fail("Bound section not ready"); return
	var point := Vector3i(164,8,52)
	var previous: int = stream.streamer.world.voxels.voxel_at(point)
	var replacement := 3 if previous == 0 else 0
	var result: Array = []
	stream.player_edit_finished.connect(func(committed: bool) -> void: result.append(committed))
	if not stream.request_edits([{"position":point,"material":replacement}],func(_p: Vector3i, _m: int) -> bool: return true):
		_fail("Cannot stage player edit"); return
	island.cave_topology_revision += 1
	await physics_frame
	await physics_frame
	if result != [false] or not stream.staged_edit.is_empty() or stream.streamer.world.voxels.voxel_at(point) != previous:
		_fail("Stale topology did not reject pending player edit atomically"); return
	if stream.is_physics_ready(section) or stream.show_section(Vector3i(11,0,3)) or stream.request_edit(Vector3i(164,5,52),0):
		_fail("Stale topology allowed publication or edit"); return
	# Reconstruct a valid later cycle before capturing: old snapshots stay stale.
	var site: Dictionary = manager.world_sites.sites[id]
	site.state = "ready_for_renewal"
	site.cycle = 1
	site.layout_seed = REGISTRY.cycle_seed(64013,id,1,"initial")
	site.room_state = {"miner":true,"foreman":true}
	site.boss_defeated = true
	site.reward_claims = {"0:treasure:player":true}
	site.world_event = {"id":"goblin_reoccupation","site_id":id,"phase":"ready_for_renewal","seed":REGISTRY.cycle_seed(64013,id,1,"goblin_reoccupation"),"objective":"Investigate the disturbance at the Goblin Mine.","completed":false}
	island.setup(64013,false)
	var renewed := MINE.new()
	if not renewed.configure(island,site):
		_fail("Cannot construct renewed fixture"); return
	island.mine = renewed
	var next: Dictionary = island.capture_section_topology(manager)
	if next.is_empty() or next.cycle != 1 or next.layout_seed != site.layout_seed or island.section_topology_current(binding,manager):
		_fail("Renewed topology did not replace old binding"); return
	manager.world_sites.sites[id].layout_seed += 1
	if not island.capture_section_topology(manager).is_empty():
		_fail("Mismatched mine seed was accepted"); return
	manager.world_site_save_valid = false
	if not island.capture_section_topology(manager).is_empty():
		_fail("Invalid mine save was accepted"); return
	manager.world_site_save_valid = true
	manager.world_sites.sites.erase(id)
	island.setup(64013,false)
	var initial := MINE.new()
	if not initial.configure(island):
		_fail("Fresh mine could not be generated"); return
	island.mine = initial
	var live := STREAM.new()
	root.add_child(live)
	if not live.configure(64013,"",3,"",384) or not live.attach_live_island(island,manager,384):
		_fail("Could not attach fresh RPG island to existing mainland stream"); return
	if not live.island_topology_current() or live.streamer.world.island_source == null:
		_fail("Fresh source binding is invalid"); return
	if not manager.world_sites.register_site(id,64013,Vector3i(island.terrain.caves.entrances[0]),["island_0_0"],REGISTRY.MINE) or not live.island_topology_current():
		_fail("Normal site discovery invalidated fresh binding"); return
	live.queue_free()
	print("ISLAND TOPOLOGY BINDING PASS")
	stream.queue_free()
	island.queue_free()
	manager.queue_free()
	root.remove_meta("outpost_classic_restoration")
	await process_frame
	quit(0)

func _fail(message: String) -> void:
	push_error("ISLAND TOPOLOGY BINDING FAIL: " + message)
	quit(1)
