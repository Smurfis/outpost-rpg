extends SceneTree
const GM=preload("res://scripts/debug/gm_commands.gd")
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
	OS.set_environment("OUTPOST_GM_MODE","1")
	OS.set_environment("OUTPOST_CONTINENTAL_WORLD","1")
	OS.set_environment("OUTPOST_UNDERGROUND_CITY","0")
	OS.set_environment("OUTPOST_PLAYABLE_WORLD","0")
	var game: Node=(load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(game)
	var world: Variant=game.terrain_surface.continental_world
	check(await _wait(func(): return game.terrain_surface.initial_generation_complete(),45.0),"Starter unavailable")
	var original: Vector3=game.hero.global_position
	OS.set_environment("OUTPOST_GM_MODE","0")
	check(GM.execute(game,".tp 0.5 512.5").begins_with("GM mode disabled"),"Disabled console accepted teleport")
	check(game.hero.global_position==original,"Disabled console moved character")
	OS.set_environment("OUTPOST_GM_MODE","1")
	var map: Variant=game.world_map
	check(map.open_map(),"Map did not open")
	map.focus=Vector3(0.5,0,512.5)
	map.target_focus=map.focus
	map.view_span=64.0
	map.target_span=64.0
	map._update_camera(map.map_camera,map.focus,0.4,64.0)
	var pixel: Vector2=map.screen.size*0.5
	var at: Vector3=map.ground_at(pixel)
	check(Vector2(at.x-0.5,at.z-512.5).length()<0.05,"Map pixel world-coordinate conversion wrong")
	map.gm_teleport=false
	check(not map.gm_teleport_at(pixel),"Disarmed map accepted teleport")
	map.gm_teleport=true
	check(map.gm_teleport_at(pixel),"Armed map did not queue teleport")
	check(game.hero.global_position.distance_to(original)<0.1,"Map teleport skipped destination gate")
	check(await _wait(func(): return not world.pending_teleport.is_finite(),90.0),"Map destination unavailable")
	check(Vector2(game.hero.global_position.x-0.5,game.hero.global_position.z-512.5).length()<0.1,"Map teleport arrived at wrong XZ")
	print("GM MAP TELEPORT RESULT: %d failures" % failures)
	game.queue_free()
	await process_frame
	quit(0 if failures==0 else 1)
