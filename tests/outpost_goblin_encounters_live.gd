extends SceneTree
const DATA=preload("res://scripts/world/expansion_terrain_data.gd")
const VISUAL=preload("res://scripts/world/goblin_city_visual.gd")
const STORE=preload("res://scripts/world/voxel_section_store.gd")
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
	OS.set_environment("OUTPOST_GOBLIN_ENCOUNTERS","1")
	OS.set_environment("OUTPOST_PLAYABLE_WORLD","0")
	var game: Node=(load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(game)
	var world: Variant=game.terrain_surface.continental_world
	check(await _wait(func(): return game.terrain_surface.initial_generation_complete(),45.0),"Starter unavailable")
	var site: Variant=world.source.underground_site
	check(site.build(64012,func(x: int,z: int)->int:return int(world.source.column(x,z).height)),"City plan unavailable")
	if site.plan.is_empty():
		quit(1)
		return
	var target:=Vector3.INF
	for marker: Dictionary in site.plan.encounters:
		if VISUAL.model_for_role(marker.role).is_empty(): continue
		for i in range(int(site.plan.descent_count),site.plan.route.size()):
			var p: Vector3i=site.plan.route[i]
			var distance:=Vector3(p).distance_to(Vector3(marker.position))
			if distance>=5.0 and distance<12.0:
				target=Vector3(p)+Vector3(0.5,0.45,0.5)
				break
		if target.is_finite(): break
	check(target.is_finite(),"No accessible encounter fixture")
	if not target.is_finite():
		quit(1)
		return
	check(world.queue_teleport(target),"City destination refused")
	check(await _wait(func(): return not world.pending_teleport.is_finite(),90.0),"City did not publish")
	var enc: Variant=world.encounters
	check(await _wait(func(): return is_instance_valid(enc.population) and not enc.population.actors.is_empty(),40.0),"No actual Goblin actors spawned")
	if not is_instance_valid(enc.population) or enc.population.actors.is_empty():
		game.queue_free()
		await process_frame
		quit(1)
		return
	var actor: Variant=enc.population.actors.values()[0]
	check(actor.admitted and actor.is_in_group("enemies") and is_instance_valid(actor.animation),"Actor lacks live combat/model")
	check(world.npc_sections.has(actor.get_instance_id()),"NPC not registered in union")
	for key: String in world.player_sections:
		check(world.stream.actor_sections.has(key),"NPC reservation displaced player floor")
	for key: String in world.npc_sections.get(actor.get_instance_id(),{}):
		check(world.stream.actor_sections.has(key),"NPC floor not retained")
	var id: String=actor.spawn_id
	var old_kills: int=game.kills
	actor.receive_damage(actor.hp+1)
	check(not actor.alive and game.kills==old_kills+1,"Actual Goblin defeat did not award RPG progression")
	check(enc._defeated(id),"Defeat receipt missing")
	game._save()
	var saved: Variant=JSON.parse_string(FileAccess.get_file_as_string(game.save_path))
	check(saved is Dictionary and saved.get("natural_cave_encounters",{}).get(id,-1)==0,"Defeat not checkpointed")
	check(world.queue_teleport(Vector3(0,0.35,0)),"Home refused")
	check(world.npc_sections.is_empty(),"Teleport retained retired Goblin sections")
	check(await _wait(func(): return not world.pending_teleport.is_finite(),60.0),"Home failed")
	check(world.queue_teleport(target),"Return to city refused")
	check(await _wait(func(): return not world.pending_teleport.is_finite(),90.0),"City return failed")
	await create_timer(2.0).timeout
	check(enc._defeated(id) and (not is_instance_valid(enc.population) or not enc.population.actors.has(id)),"Defeated actor respawned")
	print("LIVE GOBLIN ENCOUNTER RESULT: %d failures" % failures)
	game.queue_free()
	await process_frame
	quit(0 if failures==0 else 1)
