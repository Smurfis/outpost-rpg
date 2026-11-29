extends SceneTree
## Sequential graphical baseline for the existing city and world previews.
func _initialize() -> void:
	call_deferred("_run")

func _capture(label: String) -> bool:
	await RenderingServer.frame_post_draw
	return root.get_texture().get_image().save_png("user://" + label + ".png") == OK

func _run() -> void:
	if DisplayServer.get_name() == "headless":
		push_error("World Lab captures require a graphical Godot renderer")
		quit(1)
		return
	var city_scene: PackedScene = load("res://scenes/terrain_city_lab.tscn")
	var city: Node3D = city_scene.instantiate()
	root.add_child(city)
	for i in 12:
		await process_frame
	if not bool(city.get("city_ready")) or not await _capture("world-lab-city-baseline"):
		push_error("City Lab capture failed")
		quit(1)
		return
	city.queue_free()
	await process_frame
	var world_scene: PackedScene = load("res://scenes/expansion_world_preview.tscn")
	var world: Node3D = world_scene.instantiate()
	root.add_child(world)
	var terrain = world.get("data")
	var chosen: Dictionary = {}
	for z in range(-8192, 8193, 1024):
		for x in range(-8192, 8193, 1024):
			var site: Dictionary = terrain.site_at(x, z)
			if bool(site["available"]):
				chosen = site
				if str(terrain.column(int(site["x"]), int(site["z"]))["biome"]) in ["forest", "dense_forest"]:
					break
		if not chosen.is_empty() and str(terrain.column(int(chosen["x"]), int(chosen["z"]))["biome"]) in ["forest", "dense_forest"]:
			break
	if chosen.is_empty():
		push_error("No deterministic land site for World Lab capture")
		quit(1)
		return
	world.call("_jump", int(chosen["x"]), int(chosen["z"]))
	for i in 80:
		world.call("_load_one")
		await process_frame
	if not bool(world.get("ready_printed")) or not await _capture("world-lab-surface-baseline"):
		push_error("World preview capture failed")
		quit(1)
		return
	var profiler: RefCounted = world.get("profiler")
	print("WORLD LAB GRAPHICAL METRICS ",profiler.call("label",world.get("chunks").size(),world.get("pending").size(),world.get("chunk_memory_bytes"),0,RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)))
	world.queue_free()
	await process_frame
	print("WORLD LAB CAPTURE SITE ", chosen)
	print("WORLD LAB GRAPHICAL CAPTURE RESULT: 0 failures")
	quit(0)
