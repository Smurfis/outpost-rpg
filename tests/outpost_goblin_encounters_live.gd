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
	var posts: Dictionary={}
	var positions: Dictionary={}
	for marker: Dictionary in site.plan.encounters:
		if marker.get("kind")!="occupation_post": continue
		check(not positions.has(marker.position),"Duplicate occupation position")
		positions[marker.position]=true
		posts[marker.role]=marker
	for role in ["gatehouse","temple","plaza","outdoor_patrol"]:
		check(posts.has(role),"Missing explicit occupation post: "+role)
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
	# Start a second approach at a connected road near the mounted post.
	if posts.has("outdoor_patrol"):
		var mounted: Dictionary=posts.outdoor_patrol
		var feet:=Vector3(mounted.position)+Vector3(0.5,0.0,0.5)
		var approach:=Vector3.INF
		for i in range(int(site.plan.descent_count),site.plan.route.size()):
			var p:=Vector3(site.plan.route[i])+Vector3(0.5,0.45,0.5)
			if p.distance_to(feet)>4.0 and p.distance_to(feet)<9.0:
				approach=p
				break
		check(approach.is_finite(),"No road approach to mounted post")
		if approach.is_finite():
			check(world.queue_teleport(approach),"Mounted post approach refused")
			check(await _wait(func(): return not world.pending_teleport.is_finite(),90.0),"Mounted post failed to publish")
			check(await _wait(func(): return is_instance_valid(enc.population) and enc.population.actors.has(mounted.id) and enc.population.actors[mounted.id].admitted,40.0),"Mounted patrol did not spawn on actual terrain")
			if is_instance_valid(enc.population) and enc.population.actors.has(mounted.id):
				var rider: Variant=enc.population.actors[mounted.id]
				check(rider.model_id=="wolf-rider" and is_equal_approx(rider.body_radius,0.65),"Wrong mounted model or physical radius")
				var reserved: Dictionary=world.npc_sections.get(rider.get_instance_id(),{})
				check(not reserved.is_empty(),"Mounted patrol did not reserve sections")
				for key: String in reserved:
					check(world.stream.actor_sections.has(key),"Mounted reservation missing from union")
				check(not enc._admit(rider,Vector3.UP*1.0),"Mounted actor admitted a climbing move")
				check(not enc._admit(rider,Vector3(5000,0,0)),"Mounted actor admitted missing terrain")
	print("LIVE GOBLIN ENCOUNTER RESULT: %d failures" % failures)
	game.queue_free()
	await process_frame
	quit(0 if failures==0 else 1)
