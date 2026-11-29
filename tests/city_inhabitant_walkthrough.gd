extends SceneTree
var failures := 0

func check(ok: bool,message: String) -> void:
	if not ok:
		failures += 1
		push_error(message)

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var city = (load("res://scenes/terrain_city_lab.tscn") as PackedScene).instantiate()
	root.add_child(city)
	check(city.city_ready and city.inhabitant_save_safe,"City inhabitants did not load")
	if not city.city_ready or not city.inhabitant_save_safe:
		city.queue_free()
		await process_frame
		quit(1)
		return
	var sim = city.inhabitants
	var selected := ""
	for marker: Dictionary in sim.markers:
		var route: Array = sim.routes[marker.id]
		var level: int = city.plan.height_at(route[0])
		var flat := true
		for cell: Vector2i in route:
			if city.plan.height_at(cell) != level: flat = false
		if flat and route.size()>1:
			selected = marker.id
			break
	check(not selected.is_empty(),"No flat inhabitant route for walkthrough")
	var reached_return := false
	if not selected.is_empty():
		for frame in 600:
			await physics_frame
			var actor: CharacterBody3D = sim.nodes[selected]
			var p := actor.position
			var cell := Vector2i(floori(p.x),floori(p.z))
			if cell.x<0 or cell.y<0 or cell.x>=88 or cell.y>=88:
				check(false,"Inhabitant left the city bounds")
				break
			if p.y < city.plan.height_at(cell)+0.8:
				check(false,"Inhabitant fell through its floor")
				break
			if city.plan.blocks.has(Vector3i(cell.x,floori(p.y+0.05),cell.y)):
				check(false,"Inhabitant entered a solid wall")
				break
			if float(sim.phases[selected])>1.1:
				reached_return = true
				break
		check(reached_return,"Inhabitant did not reach the return leg")
	city.queue_free()
	await process_frame
	print("CITY INHABITANT WALKTHROUGH RESULT: %d failures" % failures)
	quit(0 if failures==0 else 1)
