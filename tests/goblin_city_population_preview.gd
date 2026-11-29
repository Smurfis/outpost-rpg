extends SceneTree
## Run with isolated user data after editor import. This exercises the actual
## preview scene, not the continental RPG or physical streaming controller.
var failures := 0

func _initialize() -> void:
	call_deferred("_run")

func check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		push_error(message)

func _run() -> void:
	var packed := load("res://scenes/goblin_city_population_preview.tscn") as PackedScene
	check(packed != null, "Preview loads")
	if packed == null:
		quit(1)
		return
	var scene := packed.instantiate()
	root.add_child(scene)
	await process_frame
	check(scene.get("city_ready") == true, "City plan ready")
	var population: Node3D = scene.get("population")
	check(is_instance_valid(population), "Goblin population created")
	if is_instance_valid(population):
		check(population.get_child_count() > 0 and population.get_child_count() <= 12, "Bounded population")
		var ids := {}
		for actor in population.get_children():
			var visual := actor.get_node_or_null("GoblinCityVisual")
			check(visual != null, "Real animated model attached")
			if visual == null: continue
			var id: String = visual.get("marker_id")
			check(not ids.has(id), "Stable marker not duplicated")
			ids[id] = true
		var patrols: Array = scene.get("patrols")
		check(not patrols.is_empty(), "At least one valid door patrol")
		if not patrols.is_empty():
			var actor: Node3D = patrols[0].actor
			var before := actor.position
			# Deterministic explicit visual simulation steps.
			for i in range(30): scene.call("_process", 0.05)
			check(actor.position.distance_to(before) > 0.01, "Patrol moves along route")
		# Regenerate the same city; previous population is detached and
		# identities are reproducible without accumulating actors.
		scene.call("_build")
		var rebuilt: Node3D = scene.get("population")
		check(rebuilt != null and rebuilt != population, "Population replaced on rebuild")
		if rebuilt != null:
			var new_ids := {}
			for actor in rebuilt.get_children():
				var visual := actor.get_node_or_null("GoblinCityVisual")
				if visual != null: new_ids[visual.get("marker_id")] = true
			check(new_ids == ids, "Same seed yields same population identities")
	scene.free()
	print("GOBLIN CITY PREVIEW RESULT: %d failures" % failures)
	quit(0 if failures == 0 else 1)
