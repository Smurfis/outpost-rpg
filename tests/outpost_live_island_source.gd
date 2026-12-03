extends SceneTree

func _initialize() -> void:
	OS.set_environment("OUTPOST_LIVE_ISLAND_OWNER","1")
	root.set_meta("outpost_classic_restoration",true)
	root.set_meta("outpost_new_adventure",true)
	call_deferred("_run")

func _run() -> void:
	var game = load("res://scenes/main.tscn").instantiate()
	game.save_path = "user://live-island-player.json"
	game.get_node("Dungeons").save_path = "user://live-island-dungeons.json"
	root.add_child(game)
	var terrain = game.terrain_surface
	if terrain == null or terrain.archipelago == null or terrain.continental_world == null:
		_fail("Restored RPG world is missing"); return
	var stream = terrain.continental_world.stream
	if stream == null or stream.island_topology_binding.is_empty() or not stream.island_topology_current():
		_fail("Live mainland stream did not bind validated island topology"); return
	if stream.streamer.world.island_source == null or stream.streamer.world.island_region_half != 384:
		_fail("Mixed island source was not installed"); return
	if not terrain.archipelago._loaded.is_empty() or not stream.publisher.residents.is_empty():
		_fail("Terrain owner unexpectedly changed during source attachment"); return
	var mainland = terrain.continental_world
	var area := Rect2i(240,240,48,48)
	if mainland.pending_teleport.is_finite() and mainland.island_handoff_actor_safe(area):
		_fail("Pending arrival was considered safe"); return
	# Exercise the guard after the real startup arrival has completed.
	var saved_arrival: Vector3 = mainland.pending_teleport
	mainland.pending_teleport = Vector3.INF
	if not mainland.island_handoff_actor_safe(area) or mainland.island_handoff_actor_safe(Rect2i(0,0,48,48)):
		_fail("Actor safety or protected Outpost check failed"); return
	if mainland.begin_island_handoff(area) or not stream.owner_handoff.is_empty():
		_fail("Unloaded legacy chunks were accepted for handoff"); return
	var occupant := CharacterBody3D.new()
	game.add_child(occupant)
	occupant.global_position = Vector3(250,0,250)
	if mainland.island_handoff_actor_safe(area):
		_fail("Occupied area was considered safe"); return
	occupant.queue_free()
	game.controls.navigating = true
	if mainland.island_handoff_actor_safe(area):
		_fail("Active navigation was considered safe"); return
	game.controls.navigating = false
	mainland.pending_teleport = saved_arrival
	print("OUTPOST LIVE ISLAND SOURCE PASS")
	game.queue_free()
	await process_frame
	quit(0)

func _fail(message: String) -> void:
	push_error("OUTPOST LIVE ISLAND SOURCE FAIL: " + message)
	quit(1)
