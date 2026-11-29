extends SceneTree
## Actual game scene: flag, delayed teleport, published collider, movement,
## shared map terrain and isolated progress identity. No preview scene.
const DATA = preload("res://scripts/world/expansion_terrain_data.gd")
const GM = preload("res://scripts/debug/gm_commands.gd")
var failures := 0

func check(ok: bool,message: String) -> void:
	if not ok:
		failures += 1
		push_error(message)

func _initialize() -> void:
	call_deferred("_run")

func _wait_until(predicate: Callable,seconds: float) -> bool:
	var deadline := Time.get_ticks_msec()+int(seconds*1000.0)
	while Time.get_ticks_msec()<deadline:
		if predicate.call(): return true
		await create_timer(0.05).timeout
	return false

func _run() -> void:
	OS.set_environment("OUTPOST_GM_MODE","1")
	OS.set_environment("OUTPOST_CONTINENTAL_WORLD","1")
	OS.set_environment("OUTPOST_PLAYABLE_WORLD","0")
	var source := DATA.new(64012,DATA.OUTPOST_PROFILE)
	var original := DATA.new(64012)
	check(original.column(0,0).biome=="ocean","Default world origin changed")
	check(int(source.column(0,96).height)==-5,"Starter shelf seam changed")
	check(int(source.column(0,512).height)>-2,"Mainland not present")
	check(source.column(0,512)==DATA.new(64012,DATA.OUTPOST_PROFILE).column(0,512),"Profile is not deterministic")
	var game := (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(game)
	var terrain: Node = game.get("terrain_surface")
	var mainland: Variant = terrain.get("continental_world")
	check(is_instance_valid(mainland) and mainland.initialized,"Mainland is not installed in live game")
	if not is_instance_valid(mainland) or not mainland.initialized:
		game.queue_free()
		await process_frame
		quit(1)
		return
	check(terrain.get("experimental_city")==null and terrain.get("archipelago")==null,"Competing legacy terrain is active")
	check(game.get("save_path")=="user://outpost_continental_progress_v2.json","Normal save path was not isolated")
	check(str(game.map_service.world_id).begins_with("continental-v2:"),"Map identity is not isolated")
	check(await _wait_until(func(): return terrain.initial_generation_complete(),45.0),"Home terrain did not load")
	var hero: CharacterBody3D = game.hero
	var start: Vector3 = hero.global_position
	var response := GM.execute(game,".tp 0.5 512.5")
	check(response.begins_with("Preparing destination"),"Teleport was not queued")
	check(hero.global_position.distance_to(start)<0.1,"Teleport moved before terrain publication")
	check(await _wait_until(func(): return not mainland.pending_teleport.is_finite(),90.0),"Destination publication timed out")
	if mainland.pending_teleport.is_finite():
		game.queue_free()
		await process_frame
		quit(1)
		return
	var h: float = mainland.surface_y_at(0.5,512.5)
	check(absf(hero.global_position.z-512.5)<0.5,"Hero did not arrive")
	await physics_frame
	await physics_frame
	var ray := PhysicsRayQueryParameters3D.create(Vector3(0.5,h+2,512.5),Vector3(0.5,h-1,512.5),1,[hero.get_rid()])
	var hit := root.world_3d.direct_space_state.intersect_ray(ray)
	check(not hit.is_empty() and absf(hit.position.y-h)<0.02,"Live mainland floor disagrees with sampled height")
	var cell: Dictionary = terrain.map_cell_at(0,512)
	check(not cell.is_empty() and absf(float(cell.ground_height)-h)<0.01 and cell.zone!="water","Map does not sample mainland")
	game.map_service.observe_player()
	check(game.map_service.visibility_at(hero.global_position)>0,"Mainland did not reveal on map")
	var goal := Vector3(5.5,h,512.5)
	hero.move_along_station_path(PackedVector3Array([goal]))
	check(await _wait_until(func(): return Vector2(hero.global_position.x-goal.x,hero.global_position.z-goal.z).length()<0.6,30.0),"Existing movement controller did not cross mainland")
	check(mainland.stream.visible_sections.size()<=mainland.stream.MAX_VISIBLE,"Visible section budget exceeded")
	check(await _wait_until(func(): return mainland.ecology.spawned_count>0,40.0),"Mainland ecology did not spawn on published terrain")
	check(mainland.ecology.columns.size()<=9,"Ecology exceeded its column budget")
	var resource: Node = null
	for entry: Dictionary in mainland.ecology.columns.values():
		for child in entry.root.get_children():
			if child.active and child.hits_left>1:
				resource = child
				break
		if resource!=null: break
	check(is_instance_valid(resource),"No harvestable mainland resource")
	var harvested_id := ""
	var harvested_kind := ""
	var hits_after := 0
	var inventory_after := 0
	if is_instance_valid(resource):
		harvested_id = str(resource.get_meta("natural_id"))
		harvested_kind = str(resource.harvest())
		hits_after = int(resource.hits_left)
		check(game.grant_item(harvested_kind,1)==1,"Harvest reward could not enter inventory")
		inventory_after = int(game.inventory.get(harvested_kind,0))
		game._save()
		var saved: Variant = JSON.parse_string(FileAccess.get_file_as_string(game.save_path))
		check(saved is Dictionary and saved.get("continental_harvest",{}).get("records",{}).get(harvested_id,{}).get("hits")==hits_after,"Live save omitted resident harvest")
	check(GM.execute(game,".home").begins_with("Preparing"),"Return home was not queued")
	check(await _wait_until(func(): return not mainland.pending_teleport.is_finite() and absf(hero.global_position.x)<1 and absf(hero.global_position.z)<1,60.0),"Return to starter island failed")
	print("CONTINENTAL LIVE RESULT: %d failures | worker peak %.2f ms | publication peak %.2f ms" % [failures,mainland.stream.max_mesh_usec/1000.0,mainland.stream.max_publication_usec/1000.0])
	game.queue_free()
	await process_frame
	var reopened := (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(reopened)
	var reopened_world: Variant = reopened.terrain_surface.get("continental_world")
	check(not harvested_id.is_empty() and reopened_world.ecology.history.get(harvested_id,{}).get("hits")==hits_after,"Fresh game did not restore partial harvest")
	check(int(reopened.inventory.get(harvested_kind,0))==inventory_after,"Fresh game did not restore matching inventory")
	reopened.queue_free()
	await process_frame
	print("CONTINENTAL HARVEST RELOAD RESULT: %d failures" % failures)
	quit(0 if failures==0 else 1)
