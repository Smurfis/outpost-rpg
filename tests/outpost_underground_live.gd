extends SceneTree
## Normal RPG character, same streamed mountain, no scene transitions.
const GM=preload("res://scripts/debug/gm_commands.gd")
const DATA=preload("res://scripts/world/expansion_terrain_data.gd")
var failures:=0

func check(ok: bool,message: String) -> void:
	if not ok:
		failures+=1
		push_error(message)

func _initialize() -> void:
	call_deferred("_run")

func _wait(predicate: Callable,seconds: float) -> bool:
	var deadline:=Time.get_ticks_msec()+int(seconds*1000.0)
	while Time.get_ticks_msec()<deadline:
		if predicate.call(): return true
		await create_timer(0.05).timeout
	return false

func _run() -> void:
	OS.set_environment("OUTPOST_CONTINENTAL_WORLD","1")
	OS.set_environment("OUTPOST_UNDERGROUND_CITY","1")
	OS.set_environment("OUTPOST_PLAYABLE_WORLD","0")
	var game: Node=(load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(game)
	var world: Variant=game.terrain_surface.continental_world
	check(world.initialized and world.source.profile==DATA.UNDERGROUND_PROFILE,"Physical underground profile not active")
	check(game.save_path=="user://outpost_underground_progress_v1.json","Underground save not isolated")
	check(str(game.map_service.world_id).begins_with("underground-v1:"),"Underground map identity not isolated")
	check(await _wait(func(): return game.terrain_surface.initial_generation_complete(),45.0),"Starter did not load")
	var start: Vector3=game.hero.global_position
	check(GM.execute(game,".mountain").begins_with("Preparing"),"Gateway teleport refused")
	check(game.hero.global_position.distance_to(start)<0.1,"Gateway teleported before collision")
	check(await _wait(func(): return not world.pending_teleport.is_finite(),90.0),"Gateway failed to publish")
	var site: Variant=world.source.underground_site
	check(site.build(64012,func(x: int,z: int)->int:return int(world.source.column(x,z).height)),"Site plan unavailable")
	if site.plan.is_empty():
		game.queue_free()
		await process_frame
		quit(1)
		return
	var route: Array=site.plan.route
	var waypoints:=PackedVector3Array()
	for i in range(1,mini(18,route.size())):
		waypoints.append(Vector3(route[i])+Vector3(0.5,0,0.5))
	var target: Vector3=waypoints[-1]
	game.hero.move_along_station_path(waypoints)
	check(await _wait(func(): return game.hero.global_position.distance_to(target)<0.7,25.0),"Real player did not enter mountain tunnel")
	# Probe deeper layers with the same collision-ready teleport gate;
	# this is not a claim that the entire spiral has been walked.
	var keep:=Vector3(site.plan.keep)+Vector3(0.5,0,0.5)
	check(world.queue_teleport(keep+Vector3.UP*0.45),"Keep probe teleport refused")
	check(await _wait(func(): return not world.pending_teleport.is_finite(),90.0),"Keep terrain did not publish")
	await physics_frame
	await physics_frame
	var hit:=root.world_3d.direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(keep+Vector3.UP*1.5,keep-Vector3.UP*0.8,1,[game.hero.get_rid()]))
	check(not hit.is_empty() and absf(float(hit.position.y)-keep.y)<0.05,"Keep floor missing in live RPG")
	check(game.hero.global_position.distance_to(keep)<0.7,"Player failed to reach underground keep")
	check(world.stream.visible_sections.size()<=world.stream.MAX_VISIBLE,"Underground section budget exceeded")
	check(GM.execute(game,".home").begins_with("Preparing"),"Return home refused")
	check(await _wait(func(): return not world.pending_teleport.is_finite(),60.0),"Return home failed")
	print("LIVE UNDERGROUND RESULT: %d failures" % failures)
	game.queue_free()
	await process_frame
	quit(0 if failures==0 else 1)
