extends SceneTree
## Full game graphical benchmark. No synthetic actors or alternate city lab.
## Isolated user:// directory is supplied by the launcher/CI.
const GM=preload("res://scripts/debug/gm_commands.gd")
const VISUAL=preload("res://scripts/world/goblin_city_visual.gd")
var failures:=0
var output: String
var reports: Array[Dictionary]=[]
func _initialize() -> void:
	call_deferred("_run")
func check(ok: bool,msg: String) -> void:
	if not ok:
		failures+=1
		push_error(msg)
func wait_for(predicate: Callable,seconds: float) -> bool:
	var deadline:=Time.get_ticks_msec()+int(seconds*1000.0)
	while Time.get_ticks_msec()<deadline:
		if predicate.call(): return true
		await process_frame
	return false
func travel(world: Node,target: Vector3) -> bool:
	if not world.queue_teleport(target): return false
	if not await wait_for(func(): return not world.pending_teleport.is_finite(),90.0): return false
	return true

func sample(game: Node,world: Node,label: String,occlusion: bool) -> void:
	var publisher: Node=world.stream.publisher
	publisher.set_process(occlusion and publisher.city_view_active)
	publisher.update_screen_occlusion(game.camera if occlusion else null)
	for i in 4: await process_frame
	var samples: Array[float]=[]
	var draws: Array[float]=[]
	var hidden_peak:=0
	var pairs_peak:=0
	var occlusion_peak:=0
	var sections_peak:=0
	var actors_peak:=0
	var previous:=Time.get_ticks_usec()
	var started:=previous
	# Bounded wall-clock window, with at least ten frames when feasible.
	while samples.size()<240 and Time.get_ticks_usec()-started<15000000:
		await process_frame
		var now:=Time.get_ticks_usec()
		samples.append(float(now-previous)/1000.0)
		previous=now
		draws.append(float(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)))
		hidden_peak=maxi(hidden_peak,publisher.screen_hidden)
		pairs_peak=maxi(pairs_peak,publisher.screen_pairs)
		occlusion_peak=maxi(occlusion_peak,publisher.screen_usec)
		sections_peak=maxi(sections_peak,publisher.residents.size())
		if is_instance_valid(world.encounters) and is_instance_valid(world.encounters.population):
			actors_peak=maxi(actors_peak,world.encounters.population.actors.size())
		if samples.size()>=10 and now-started>=2000000: break
	check(samples.size()>=3,"Insufficient rendered frames in "+label)
	if samples.is_empty(): return
	samples.sort()
	draws.sort()
	var row: Dictionary={"phase":label,"screen_occlusion":occlusion,"frames":samples.size(),"p50_ms":samples[ceili(samples.size()*0.5)-1],"p95_ms":samples[ceili(samples.size()*0.95)-1],"draw_calls_median":draws[ceili(draws.size()*0.5)-1],"screen_hidden_peak":hidden_peak,"screen_pairs_peak":pairs_peak,"screen_cpu_peak_ms":float(occlusion_peak)/1000.0,"resident_peak":sections_peak,"actors_peak":actors_peak,"worker_peak_ms":world.stream.max_mesh_usec/1000.0,"publication_peak_ms":world.stream.max_publication_usec/1000.0,"native_jobs":world.stream.native_jobs,"native_direct_jobs":world.stream.native_packed_jobs,"gdscript_jobs":world.stream.gdscript_jobs,"position":str(game.hero.global_position),"city_view":publisher.city_view_active,"static_mib":Performance.get_monitor(Performance.MEMORY_STATIC)/1048576.0}
	reports.append(row)
	print("LIVE CITY BENCH "+JSON.stringify(row))
	await RenderingServer.frame_post_draw
	var img:=root.get_texture().get_image()
	check(img!=null and not img.is_empty(),"Missing graphical capture")
	if img!=null and not img.is_empty():
		check(img.save_png(output+"/"+label+".png")==OK,"Capture write failed")
	publisher.set_process(false)
	publisher.update_screen_occlusion(null)

func _run() -> void:
	if DisplayServer.get_name()=="headless":
		push_error("Live city benchmark requires graphics")
		quit(1)
		return
	output=OS.get_environment("OUTPOST_BENCH_OUTPUT")
	if output.is_empty(): output=ProjectSettings.globalize_path("user://renderer-city-benchmark")
	check(DirAccess.make_dir_recursive_absolute(output)==OK,"Could not create benchmark output")
	var expected:=OS.get_environment("OUTPOST_EXPECT_RENDERER")
	var method:=RenderingServer.get_current_rendering_method()
	if not expected.is_empty(): check(method==expected,"Renderer fallback")
	for flag in ["OUTPOST_GM_MODE","OUTPOST_CONTINENTAL_WORLD","OUTPOST_UNDERGROUND_CITY","OUTPOST_GOBLIN_ENCOUNTERS","OUTPOST_DISTANT_LOD","OUTPOST_LOD_VEGETATION","OUTPOST_LOD_CURTAINS","OUTPOST_LOD_HAZE","OUTPOST_PACKED_MESH","OUTPOST_VERTEX_COMPRESSION","OUTPOST_CUTAWAY_CULLING","OUTPOST_SCREEN_OCCLUSION"]: OS.set_environment(flag,"1")
	OS.set_environment("OUTPOST_PLAYABLE_WORLD","0")
	OS.set_environment("OUTPOST_ADAPTIVE_DISTANCE","0")
	var game: Node=(load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(game)
	var world: Node=game.terrain_surface.continental_world
	if not is_instance_valid(world):
		push_error("Live continental world missing")
		quit(1)
		return
	check(await wait_for(func(): return game.terrain_surface.initial_generation_complete(),60.0),"Starter unavailable")
	var site: Variant=world.source.underground_site
	check(site.build(64012,func(x: int,z: int)->int: return int(world.source.column(x,z).height)),"City plan unavailable")
	if site.plan.is_empty():
		quit(1)
		return
	GM.execute(game,".time day")
	var gate: Vector3i=site.plan.gateway
	check(await travel(world,Vector3(gate)+Vector3(0.5,0.45,0.5)),"Gateway teleport failed")
	await sample(game,world,"gateway",false)
	var target:=Vector3.INF
	for marker: Dictionary in site.plan.encounters:
		if VISUAL.model_for_role(marker.role).is_empty(): continue
		for i in range(int(site.plan.descent_count),site.plan.route.size()):
			var cell: Vector3i=site.plan.route[i]
			var distance:=Vector3(cell).distance_to(Vector3(marker.position))
			if distance>=5.0 and distance<12.0:
				target=Vector3(cell)+Vector3(0.5,0.45,0.5)
				break
		if target.is_finite(): break
	if not target.is_finite() or not await travel(world,target):
		push_error("City encounter teleport failed")
		quit(1)
		return
	check(await wait_for(func(): return is_instance_valid(world.encounters.population) and not world.encounters.population.actors.is_empty(),40.0),"No actual Goblins spawned")
	check(world.is_underground(game.hero.global_position),"Encounter not underground")
	# Same camera and live world, policy off/on; no FPS threshold on software.
	for yaw in 2:
		game.camera_angle_target=float(yaw)*PI*0.5
		game.camera_angle=game.camera_angle_target
		for i in 4: await process_frame
		await sample(game,world,"encounter-%d-baseline"%yaw,false)
		await sample(game,world,"encounter-%d-occlusion"%yaw,true)
	var keep: Vector3i=site.plan.keep
	check(await travel(world,Vector3(keep)+Vector3(0.5,0.45,0.5)),"Keep teleport failed")
	await sample(game,world,"keep-baseline",false)
	await sample(game,world,"keep-occlusion",true)
	check(world.stream.visible_sections.size()<=world.stream.MAX_VISIBLE,"Resident budget exceeded")
	var report:=FileAccess.open(output+"/summary.json",FileAccess.WRITE)
	if report!=null:
		report.store_string(JSON.stringify({"renderer":method,"driver":RenderingServer.get_current_rendering_driver_name(),"adapter":RenderingServer.get_video_adapter_name(),"failures":failures,"phases":reports},"  "))
		report.close()
	else: check(false,"Summary write failed")
	game.queue_free()
	await process_frame
	print("LIVE CITY BENCH RESULT: %d failures | %d phases" % [failures,reports.size()])
	quit(1 if failures else 0)
