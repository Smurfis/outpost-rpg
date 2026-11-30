extends SceneTree
## Normal RPG character, same streamed mountain, no scene transitions.
const GM=preload("res://scripts/debug/gm_commands.gd")
const DATA=preload("res://scripts/world/expansion_terrain_data.gd")
var failures:=0

func capture(label: String) -> void:
	if DisplayServer.get_name()=="headless" or OS.get_environment("OUTPOST_CAPTURE_WALK")!="1": return
	await RenderingServer.frame_post_draw
	check(root.get_texture().get_image().save_jpg("user://walk-"+label+".jpg",0.85)==OK,"Could not capture "+label)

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
	OS.set_environment("OUTPOST_GOBLIN_ENCOUNTERS","0")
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
	# The normal movement controller must visit every route cell in order.
	# No mid-route teleport, direct transform write or collision bypass.
	var hero: CharacterBody3D=game.hero
	hero.gm_speed_multiplier=1.7
	var walked:=1
	var lowest:=hero.global_position.y
	var frame_times:=PackedFloat64Array()
	var previous:=Time.get_ticks_usec()
	await capture("gateway")
	var waypoints:=PackedVector3Array()
	for i in range(1,route.size()):
		waypoints.append(Vector3(route[i])+Vector3(0.5,0,0.5))
	hero.move_along_station_path(waypoints)
	for i in range(1,route.size()):
		var target:=Vector3(route[i])+Vector3(0.5,0,0.5)
		var deadline:=Time.get_ticks_msec()+10000
		while hero.station_waypoints.size()>route.size()-1-i and Time.get_ticks_msec()<deadline:
			await physics_frame
			var now:=Time.get_ticks_usec()
			frame_times.append((now-previous)/1000.0)
			previous=now
		var reached: bool=hero.station_waypoints.size()<=route.size()-1-i and hero.global_position.distance_to(target)<1.6
		if not reached:
			check(false,"Walkthrough stalled at cell %d: actual %s target %s" % [i,str(hero.global_position),str(target)])
			break
		walked+=1
		if world.is_underground(hero.global_position):
			var support:=Vector3(route[i])
			check(not world.cutaway_hides_hit(support+Vector3(0.5,0,0.5),Vector3.UP),"Route floor clipped at "+str(i))
		if i==int(site.plan.portal_count)+8 or i==int(site.plan.descent_count)/2 or i==route.size()-2:
			await capture("cell-"+str(i))
		lowest=minf(lowest,hero.global_position.y)
		if i%80==0: print("UNDERGROUND WALK CHECKPOINT: ",i," / ",route.size()," at ",hero.global_position)
	check(walked==route.size(),"Full entrance-to-keep traversal incomplete")
	if not frame_times.is_empty():
		frame_times.sort()
		print("WALK PHYSICS INTERVAL p95 ms=",frame_times[ceili(frame_times.size()*0.95)-1]," max ms=",frame_times[-1]," aperture rebuilds=",world.aperture.rebuilds," peak rebuild ms=",world.aperture.peak_usec/1000.0)
	var keep:=Vector3(site.plan.keep)+Vector3(0.5,0,0.5)
	check(lowest<5.0,"Player did not descend into city")
	check(world.update_cutaway(hero.global_position),"Underground cutaway not enabled")
	check(bool(world.stream.publisher.material.get_shader_parameter("underground_cutaway")),"Visual shader cutaway disabled")
	check(world.city_view_active and world.stream.publisher.city_view_active,"City capped mesh not active")
	var previous_yaw: float=game.camera_angle
	var foot:=floorf(hero.global_position.y+0.15)
	var origin:=Vector3(hero.global_position.x,foot,hero.global_position.z)
	for angle: float in [0.0,PI*0.5,PI,PI*1.5]:
		game.camera_angle=angle
		world.update_cutaway(hero.global_position)
		var direction:=Vector3(sin(angle),0,cos(angle))
		var sample:=origin+direction
		var local_floor: float=world.city_floor_at(sample)
		check(is_finite(local_floor),"City floor metadata unavailable at yaw "+str(angle))
		sample.y=local_floor
		check(not world.cutaway_hides_hit(sample),"Elevated walkable floor hidden")
		check(world.cutaway_hides_hit(origin+Vector3.UP*4.0),"Overhead rock not opened")
		check(not world.cutaway_hides_hit(origin-direction*12.0+Vector3.UP*4.0),"Rear geology clipped")
		game.camera_angle_target=angle
		await process_frame
		await capture("keep-yaw-"+str(roundi(rad_to_deg(angle))))
	game.camera_angle=previous_yaw
	world.update_cutaway(hero.global_position)
	game.map_service.observe_player()
	var data: Variant=game.map_service.underground_map
	check(data.floors().size()>=4,"Walkthrough did not discover independent floors")
	var restored:=preload("res://scripts/map/underground_map_data.gd").new()
	restored.import_cells(data.export_cells())
	check(restored.cells==data.cells,"Underground floor save roundtrip lost cells")
	check(game.world_map.open_map(),"Underground full map refused")
	check(game.world_map.underground_panel.visible,"Underground floor UI missing")
	var current: int=game.world_map.underground_view.selected_band
	game.world_map.underground_view.select_floor(1)
	check(game.world_map.underground_view.selected_band!=current,"Higher explored floor not selectable")
	game.world_map.close_map()
	await physics_frame
	await physics_frame
	var hit:=root.world_3d.direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(keep+Vector3.UP*1.5,keep-Vector3.UP*0.8,1,[game.hero.get_rid()]))
	check(not hit.is_empty() and absf(float(hit.position.y)-keep.y)<0.05,"Keep floor missing in live RPG")
	check(game.hero.global_position.distance_to(keep)<0.7,"Player failed to reach underground keep")
	check(world.stream.visible_sections.size()<=world.stream.MAX_VISIBLE,"Underground section budget exceeded")
	check(GM.execute(game,".home").begins_with("Preparing"),"Return home refused")
	check(await _wait(func(): return not world.pending_teleport.is_finite(),60.0),"Return home failed")
	check(not world.update_cutaway(game.hero.global_position),"Cutaway remained enabled after exit")
	print("LIVE UNDERGROUND RESULT: %d failures | walked %d/%d route cells" % [failures,walked,route.size()])
	game.queue_free()
	await process_frame
	quit(0 if failures==0 else 1)
