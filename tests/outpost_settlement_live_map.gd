extends SceneTree
## Real Outpost settlement publication, map cache invalidation and discovery.
## The GM jump deliberately exercises the pre-publication collision gate.
const GM = preload("res://scripts/debug/gm_commands.gd")
var failures := 0

func check(ok: bool,message: String) -> void:
	if not ok:
		failures += 1
		push_error(message)

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	OS.set_environment("OUTPOST_GM_MODE","1")
	OS.set_environment("OUTPOST_CONTINENTAL_WORLD","0")
	OS.set_environment("OUTPOST_PLAYABLE_WORLD","1")
	var game := (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(game)
	var terrain: Node = game.terrain_surface
	var city: Variant = terrain.get("experimental_city")
	var service: Node = game.map_service
	check(is_instance_valid(city),"Settlement not attached to real game")
	if not is_instance_valid(city):
		game.queue_free()
		await process_frame
		quit(1)
		return
	var hero: CharacterBody3D = game.hero
	var start: Vector3 = hero.global_position
	var key := Vector2i(floori(124.0/12.0),floori(-173.0/12.0))
	var version_before := int(service.chunk_versions.get(key,0))
	service.cache.chunks[key] = {Vector2i(124,-173):{"height":-2.82,"zone":"water"}}
	check(city.map_cell_at(124,-173).is_empty(),"Unpublished city leaked through map")
	check(GM.execute(game,".tp 124 -173").begins_with("Preparing settlement"),"Settlement teleport did not queue")
	check(hero.global_position.distance_to(start)<0.1,"Hero moved before collision registration")
	var deadline := Time.get_ticks_msec()+120000
	while Time.get_ticks_msec()<deadline and not city.failed and (not city.city_ready or city.pending_teleport.is_finite()):
		await create_timer(0.05).timeout
	check(city.city_ready and not city.pending_teleport.is_finite(),"Settlement publication timed out")
	if not city.city_ready:
		game.queue_free()
		await process_frame
		quit(1)
		return
	check(int(service.chunk_versions.get(key,0))>version_before,"Published settlement failed to invalidate old map terrain")
	var cell: Dictionary = terrain.map_cell_at(124,-173)
	check(cell.has("map_color") and cell.get("zone","")!="water","City voxel footprint missing from shared map sampler")
	var marker: Dictionary = city.map_marker()
	check(not marker.is_empty(),"Published city missing marker")
	service.observe_player()
	service.refresh_entities()
	check(service.known.has(marker.id),"Explored settlement marker missing")
	var at := hero.global_position
	var ground: float = city.surface_y_at(at.x,at.z)
	await physics_frame
	await physics_frame
	var hit := root.world_3d.direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(at.x,ground+1.5,at.z),Vector3(at.x,ground-0.8,at.z),1,[hero.get_rid()]))
	check(not hit.is_empty() and absf(hit.position.y-ground)<0.05,"Settlement destination has no matching floor collider")
	print("SETTLEMENT LIVE MAP RESULT: %d failures | worker %.2f ms | peak mesh publication %.2f ms" % [failures,city.worker_usec/1000.0,city.peak_build_usec/1000.0])
	game.queue_free()
	await process_frame
	quit(0 if failures==0 else 1)
