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
	check(city.city_ready and city.player is CharacterBody3D,"City or physical player failed to load")
	var start: Vector2i = city.plan.start
	var goal := Vector2i(-1,-1)
	for d in [Vector2i.UP,Vector2i.DOWN,Vector2i.LEFT,Vector2i.RIGHT]:
		var q: Vector2i = start+d
		if city.plan.walkable(q) and city.plan.height_at(q)==city.plan.height_at(start):
			goal = q
			break
	check(goal != Vector2i(-1,-1),"No nearby flat route for fixture")
	for i in 5: await physics_frame
	var pos_before: Vector3 = city.player.global_position
	city._route(goal)
	check(not city.path.is_empty(),"City route was not requested")
	for i in 180:
		await physics_frame
		if city.path.is_empty(): break
	check(city.path.is_empty() and city._player_cell()==goal,"Physical player failed to reach route destination")
	check(city.player.global_position.distance_to(pos_before)>0.5,"Player did not physically move")
	check(city.player.is_on_floor(),"Player did not remain on a collision floor")
	var floor_y: float = city.plan.height_at(goal)+1.0
	var from := Vector3(goal.x+0.5,floor_y+3.0,goal.y+0.5)
	var query := PhysicsRayQueryParameters3D.create(from,from+Vector3.DOWN*5.0,1)
	var hit := root.world_3d.direct_space_state.intersect_ray(query)
	check(not hit.is_empty() and absf(hit.position.y-floor_y)<0.05,"City visible floor and physical collider disagree")
	city._route(city.plan.goal)
	check(not city.path.is_empty(),"Keep route was not planned")
	for i in 1800:
		await physics_frame
		if city.path.is_empty(): break
	check(city.path.is_empty() and city._player_cell()==city.plan.goal,"Physical player could not reach the keep")
	if DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		check(root.get_texture().get_image().save_png("user://city-physical-keep.png") == OK,"Could not capture physical city traversal")
	city._route(start)
	check(not city.path.is_empty(),"Return route was not planned")
	for i in 1800:
		await physics_frame
		if city.path.is_empty(): break
	check(city.path.is_empty() and city._player_cell()==start,"Physical player could not return to the entrance")
	city.queue_free()
	await process_frame
	print("CITY PHYSICAL TRAVERSAL RESULT: %d failures" % failures)
	quit(0 if failures==0 else 1)
