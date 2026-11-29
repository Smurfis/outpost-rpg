extends SceneTree
var failures := 0

func check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		push_error(message)

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var packed := load("res://scenes/terrain_city_lab.tscn") as PackedScene
	var city := packed.instantiate()
	root.add_child(city)
	city.set_process(false)
	city.set_physics_process(false)
	check(city.city_ready and city.inhabitant_save_safe,"City population failed to load")
	var sim = city.inhabitants
	check(not sim.markers.is_empty(),"No inhabitants were created")
	var id: String = sim.markers[0].id
	check(sim.nodes[id] is CharacterBody3D,"Inhabitant is not a physical body")
	var route_cell: Vector2i = sim.routes[id][0]
	var route_y: int = city.plan.height_at(route_cell)
	check(not sim.allows_patch({Vector3i(route_cell.x,route_y,route_cell.y):-1}),"Inhabitant route floor could be removed")
	check(not sim.allows_patch({Vector3i(route_cell.x,route_y+1,route_cell.y):2}),"Inhabitant route could be walled off")
	var position_before: Vector3 = sim.nodes[id].position
	for i in 30:
		await physics_frame
		sim.update(1.0/60.0)
		if sim.phases[id] > 0.0 and sim.nodes[id].position != position_before: break
	check(sim.phases[id] > 0.0 and sim.nodes[id].position != position_before,"Inhabitant did not follow its route")
	check(sim.nodes[id].is_on_floor(),"Inhabitant did not remain on physical terrain")
	for marker: Dictionary in sim.markers:
		var route: Array = sim.routes[marker.id]
		for i in route.size():
			var cell: Vector2i = route[i]
			check(city.plan.walkable(cell),"NPC route crosses a blocked cell")
			if i > 0:
				var previous: Vector2i = route[i-1]
				check(absi(previous.x-cell.x)+absi(previous.y-cell.y)==1 and absi(city.plan.height_at(previous)-city.plan.height_at(cell))<=1,"NPC route has an invalid step")
	check(city._save_inhabitants(),"Could not persist NPC progress")
	var phase: float = sim.phases[id]
	var save_path: String = city.inhabitant_save_path
	city.queue_free()
	await process_frame
	var second := packed.instantiate()
	root.add_child(second)
	second.set_process(false)
	second.set_physics_process(false)
	check(second.inhabitant_save_safe and is_equal_approx(second.inhabitants.phases[id],phase),"NPC progress did not survive reload")
	var save = second.edits.read_json(save_path)
	save.identity = "different-city"
	check(second.edits.write_json(save_path,save),"Could not create invalid fixture")
	second.queue_free()
	await process_frame
	var third := packed.instantiate()
	root.add_child(third)
	third.set_process(false)
	third.set_physics_process(false)
	check(not third.inhabitant_save_safe,"Mismatched NPC save must be rejected")
	check(not third._save_inhabitants(),"Invalid save must not be overwritten")
	check(third.edits.read_json(save_path).identity == "different-city","Invalid fixture was overwritten")
	third.queue_free()
	await process_frame
	print("CITY INHABITANTS RESULT: %d failures" % failures)
	quit(0 if failures == 0 else 1)
