extends SceneTree
## Actual main scene, generated siege post, physical Cyclops and live crater.
## A locked slam is triggered explicitly to make the impact deterministic.
const GM=preload("res://scripts/debug/gm_commands.gd")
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
	OS.set_environment("OUTPOST_GM_MODE","1")
	OS.set_environment("OUTPOST_CONTINENTAL_WORLD","1")
	OS.set_environment("OUTPOST_UNDERGROUND_CITY","1")
	OS.set_environment("OUTPOST_GOBLIN_ENCOUNTERS","1")
	OS.set_environment("OUTPOST_PLAYABLE_WORLD","0")
	var game: Node=(load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(game)
	var world: Variant=game.terrain_surface.continental_world
	check(await _wait(func(): return game.terrain_surface.initial_generation_complete(),45.0),"Starter unavailable")
	var site: Variant=world.source.underground_site
	check(site.build(64012,func(x: int,z: int)->int:return int(world.source.column(x,z).height)),"Site unavailable")
	if site.plan.is_empty():
		quit(1)
		return
	var siege: Dictionary={}
	for marker: Dictionary in site.plan.encounters:
		if marker.role=="siege_encounter": siege=marker
	check(not siege.is_empty() and not siege.get("impact_cells",[]).is_empty(),"No usable siege arena")
	if siege.is_empty() or siege.get("impact_cells",[]).is_empty():
		quit(1)
		return
	var target:=Vector3.INF
	var feet:=Vector3(siege.position)+Vector3(0.5,0,0.5)
	for i in range(int(site.plan.descent_count),site.plan.route.size()):
		var p:=Vector3(site.plan.route[i])+Vector3(0.5,0.45,0.5)
		if p.distance_to(feet)>4.0 and p.distance_to(feet)<10.0:
			target=p
			break
	check(target.is_finite(),"No connected siege approach")
	if not target.is_finite():
		quit(1)
		return
	check(GM.execute(game,".cyclops").begins_with("Preparing"),"GM siege shortcut refused")
	check(world.pending_teleport.is_finite(),"GM siege shortcut did not queue collision-ready destination")
	check(await _wait(func(): return not world.pending_teleport.is_finite(),90.0),"Siege terrain failed")
	var enc: Variant=world.encounters
	var craters: Variant=world.craters
	var store: STORE=world.stream.streamer.world.voxels
	check(await _wait(func(): return is_instance_valid(enc.population) and enc.population.actors.has(siege.id) and enc.population.actors[siege.id].admitted,40.0),"Cyclops failed to spawn")
	if not is_instance_valid(enc.population) or not enc.population.actors.has(siege.id):
		quit(1)
		return
	var actor: Variant=enc.population.actors[siege.id]
	check(actor.model_id=="siege-cyclops" and actor.body_height==3.6,"Wrong siege body")
	check(world.npc_sections.has(actor.get_instance_id()),"Siege actor reservation missing")
	# Freeze AI for a deterministic locked attack, without altering collision
	# or the real impact callback. Other actors also retain their bodies.
	for other in enc.population.actors.values(): other.set_physics_process(false)
	enc.population.set_physics_process(false)
	var chosen:=Vector3i.ZERO
	var found:=false
	for p: Vector3i in siege.impact_cells:
		if not craters._eligible(p): continue
		var center:=Vector3(p)+Vector3(0.5,1,0.5)
		if center.distance_to(game.hero.global_position)<3.0 or center.distance_to(actor.global_position)<2.0: continue
		chosen=p
		found=true
		break
	check(found,"No unoccupied supported impact cell")
	if not found:
		quit(1)
		return
	var original:=store.voxel_at(chosen)
	var journal:=store.serialise_edits()
	var map_data: Variant=game.map_service.underground_map
	map_data.cells[chosen+Vector3i.UP]=true
	actor.pending_attack="slam"
	actor.target_point=Vector3(chosen)+Vector3(0.5,1.0,0.5)
	actor.attack_serial+=1
	actor._resolve_attack(true)
	check(not craters.pending.is_empty(),"Actual Cyclops slam did not queue temporary crater")
	check(store.voxel_at(chosen)==original,"Crater became authoritative before publication")
	check(craters.crack_visuals.has(chosen) and craters.pickups.is_empty() and int(craters.pending.get("token",-1))==0,"Missing crack-only phase")
	check(await _wait(func(): return craters.active.has(chosen),20.0),"Crater did not commit")
	check(store.voxel_at(chosen)==STORE.AIR and store.base_at_xyz(chosen.x,chosen.y,chosen.z)==original,"Crater modified base or failed to remove floor")
	check(store.serialise_edits()==journal,"Crater leaked into permanent journal")
	check(craters.crack_visuals.is_empty() and craters.pickups.has(chosen),"Committed break did not replace crack with pickup")
	check(map_data.display_cells().has(chosen) and map_data.cells.has(chosen+Vector3i.UP),"Map did not preserve base discovery and project crater")
	await physics_frame
	await physics_frame
	var center:=Vector3(chosen)+Vector3(0.5,1,0.5)
	var hit:=root.world_3d.direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(center+Vector3.UP*1.2,center-Vector3.UP*1.5,1,[game.hero.get_rid()]))
	check(not hit.is_empty() and absf(float(hit.position.y)-float(chosen.y))<0.06,"Crater collision did not descend one voxel")
	check(world.stream.save_edits(),"Checkpoint failed with committed temporary crater")
	check(store.serialise_edits()==journal,"Checkpoint persisted temporary occupancy")
	# Use the normal collision-ready gate to stand in the crater, then age
	# the clock to expiry deterministically without modifying any voxel.
	check(world.queue_teleport(Vector3(chosen)+Vector3(0.5,0.45,0.5)),"Crater destination refused")
	check(await _wait(func(): return not world.pending_teleport.is_finite(),30.0),"Crater teleport timed out")
	check(Vector2(game.hero.global_position.x-center.x,game.hero.global_position.z-center.z).length()<0.1,"Player did not arrive in crater")
	check(await _wait(func(): return game.opened_world_objects.has(craters._receipt(chosen)),5.0),"Player did not collect block pickup")
	check(not craters.pickups.has(chosen) and craters.collected_count>0,"Collected pickup was not retired")
	var inventory_after: int=game.inventory.get("stone",0)
	craters._spawn_pickup(chosen,original)
	check(not craters.pickups.has(chosen) and int(game.inventory.get("stone",0))==inventory_after,"Repeated break generated duplicate salvage")
	var checkpoint: Variant=JSON.parse_string(FileAccess.get_file_as_string(game.save_path))
	check(checkpoint is Dictionary and checkpoint.get("opened_world_objects",{}).has(craters._receipt(chosen)),"Salvage claim missing from player checkpoint")
	craters.now+=21.0
	await create_timer(0.6).timeout
	check(craters.active.has(chosen) and store.voxel_at(chosen)==STORE.AIR,"Regeneration intersected player")
	check(world.queue_teleport(Vector3(0,0.35,0)),"Home teleport refused")
	check(await _wait(func(): return not world.pending_teleport.is_finite(),60.0),"Home arrival failed")
	check(await _wait(func(): return craters.active.is_empty() and craters.pending.is_empty(),40.0),"Crater did not regenerate after departure")
	check(store.temporary_air.is_empty() and store.serialise_edits()==journal,"Recovery left temporary or permanent damage")
	check(craters.pickups.is_empty() and craters.crack_visuals.is_empty(),"Recovery left uncollected rubble or cracks")
	check(map_data.temporary_floors.is_empty() and map_data.cells.has(chosen+Vector3i.UP),"Map did not restore floor")
	print("LIVE CYCLOPS REGENERATION RESULT: %d failures | %d removed | %d restored" % [failures,craters.removed_count,craters.restored_count])
	game.queue_free()
	await process_frame
	quit(0 if failures==0 else 1)
