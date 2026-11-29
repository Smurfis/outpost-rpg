extends SceneTree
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
	OS.set_environment("OUTPOST_PLAYABLE_WORLD","0")
	OS.set_environment("OUTPOST_DISTANT_LOD","1")
	var game: Node=(load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(game)
	var world: Variant=game.terrain_surface.continental_world
	var bridge: Variant=world.lod_bridge
	var combined:=OS.get_environment("OUTPOST_UNDERGROUND_CITY")=="1"
	if combined: check(world.encounters!=null and world.craters!=null,"Combined encounter owners missing")
	check(bridge!=null,"Live LOD bridge missing")
	if bridge==null:
		game.queue_free()
		await process_frame
		quit(1)
		return
	check(await _wait(func(): return game.terrain_surface.initial_generation_complete(),45.0),"Starter failed to load")
	check(GM.execute(game,".tp 0.5 512.5").begins_with("Preparing"),"Mainland teleport failed")
	check(bridge.lod.visible_cells().is_empty(),"Teleport did not retire distant proxies")
	check(await _wait(func(): return not world.pending_teleport.is_finite(),90.0),"Destination failed")
	check(await _wait(func(): return bridge.lod.visible_cells().size()>10,60.0),"Distant tiles did not populate")
	var cells: Dictionary=bridge.lod.visible_cells()
	check(not cells.is_empty(),"No visual tiles")
	for cell: Vector2i in bridge.exclusions():
		check(not cells.has(cell),"Physical ownership overlaps a distant proxy")
	if not cells.is_empty():
		var cell: Vector2i=cells.keys()[0]
		check(bridge.reserve_site("fixture",Rect2i(cell*16,Vector2i(16,16))),"Site reservation refused")
		check(not bridge.lod.visible_cells().has(cell),"Reserved site proxy was not retired immediately")
		await physics_frame
		check(not bridge.lod.visible_cells().has(cell),"Reserved site proxy returned")
		bridge.release_site("fixture")
	var at: Vector3=game.hero.global_position
	var h: float=world.surface_y_at(at.x,at.z)
	await physics_frame
	var hit:=root.world_3d.direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(at.x,h+2,at.z),Vector3(at.x,h-1,at.z),1,[game.hero.get_rid()]))
	check(not hit.is_empty() and absf(float(hit.position.y)-h)<0.05,"Physical floor changed with LOD")
	for child in bridge.lod.get_children():
		check(child is MeshInstance3D and child.get_child_count()==0,"Proxy has gameplay children")
	var goal:=Vector3(5.5,h,512.5)
	game.hero.move_along_station_path(PackedVector3Array([goal]))
	check(await _wait(func(): return Vector2(game.hero.global_position.x-goal.x,game.hero.global_position.z-goal.z).length()<0.6,30.0),"Movement failed with LOD")
	var stats: Dictionary=bridge.lod.stats()
	check(bool(stats.vegetation_enabled)==(OS.get_environment("OUTPOST_LOD_VEGETATION")=="1"),"Vegetation flag mismatch")
	check(bool(stats.skirts_enabled)==(OS.get_environment("OUTPOST_LOD_CURTAINS")=="1"),"Curtain flag mismatch")
	if combined:
		check(GM.execute(game,".mountain").begins_with("Preparing"),"Combined mountain teleport refused")
		check(await _wait(func(): return not world.pending_teleport.is_finite(),90.0),"Combined mountain failed")
		# Enter the actual underground stratum using the verified plan, gated
		# by physical publication rather than moving the transform directly.
		var site: Variant=world.source.underground_site
		check(site.build(64012,func(x: int,z: int)->int:return int(world.source.column(x,z).height)),"Mountain plan unavailable")
		if not site.plan.is_empty():
			var keep:=Vector3(site.plan.keep)+Vector3(0.5,0.45,0.5)
			check(world.queue_teleport(keep),"Combined keep destination refused")
			check(await _wait(func(): return not world.pending_teleport.is_finite(),90.0),"Combined keep failed")
			check(world.is_underground(game.hero.global_position),"Not underground at keep")
			await physics_frame
			check(bridge.lod.visible_cells().is_empty(),"Distant proxies obscure underground slice")
			check(world.update_cutaway(game.hero.global_position),"Combined cutaway failed")
	check(GM.execute(game,".home").begins_with("Preparing"),"Return home failed")
	check(bridge.lod.visible_cells().is_empty(),"Return teleport left stale proxies")
	check(await _wait(func(): return not world.pending_teleport.is_finite(),60.0),"Home arrival failed")
	print("LIVE LOD RESULT: %d failures | %s" % [failures,str(stats)])
	game.queue_free()
	await process_frame
	quit(0 if failures==0 else 1)
