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
	print("OUTPOST LIVE ISLAND SOURCE PASS")
	game.queue_free()
	await process_frame
	quit(0)

func _fail(message: String) -> void:
	push_error("OUTPOST LIVE ISLAND SOURCE FAIL: " + message)
	quit(1)
