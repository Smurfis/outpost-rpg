extends SceneTree
## Full game graphical benchmark. No synthetic actors or alternate city lab.
## Isolated user:// directory is supplied by the launcher/CI.
const QUALITY=preload("res://scripts/world/renderer_quality_budget.gd")
const CAMERA_BUDGET=preload("res://scripts/world/renderer_camera_budget.gd")
const FLOOR_AUDIT=preload("res://scripts/debug/renderer_floor_audit.gd")
const GM=preload("res://scripts/debug/gm_commands.gd")
const VISUAL=preload("res://scripts/world/goblin_city_visual.gd")
var failures:=0
var output: String
var reports: Array[Dictionary]=[]
var gateway_only:=false
var quality_ablation:=false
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
	var pass_samples: Dictionary={"visible_draws":[],"shadow_draws":[],"canvas_draws":[],"visible_primitives":[],"shadow_primitives":[]}
	var process_peak:=0.0
	var physics_peak:=0.0
	var primitives_peak:=0
	var hidden_peak:=0
	var pairs_peak:=0
	var occlusion_peak:=0
	var sections_peak:=0
	var lod_tiles_peak:=0
	var lod_pending_peak:=0
	var lod_instances_peak:=0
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
		var pass_counts:=QUALITY.pass_counts(root)
		for key: String in pass_samples: pass_samples[key].append(pass_counts[key])
		process_peak=maxf(process_peak,Performance.get_monitor(Performance.TIME_PROCESS)*1000.0)
		physics_peak=maxf(physics_peak,Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS)*1000.0)
		primitives_peak=maxi(primitives_peak,int(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)))
		hidden_peak=maxi(hidden_peak,publisher.screen_hidden)
		pairs_peak=maxi(pairs_peak,publisher.screen_pairs)
		occlusion_peak=maxi(occlusion_peak,publisher.screen_usec)
		sections_peak=maxi(sections_peak,publisher.residents.size())
		if world.lod_bridge!=null:
			var ls: Dictionary=world.lod_bridge.lod.stats()
			lod_tiles_peak=maxi(lod_tiles_peak,int(ls.visible_tiles))
			lod_pending_peak=maxi(lod_pending_peak,int(ls.pending_tiles))
			lod_instances_peak=maxi(lod_instances_peak,int(ls.render_instances))
		if is_instance_valid(world.encounters) and is_instance_valid(world.encounters.population):
			actors_peak=maxi(actors_peak,world.encounters.population.actors.size())
		if samples.size()>=10 and now-started>=2000000: break
	check(samples.size()>=3,"Insufficient rendered frames in "+label)
	if samples.is_empty(): return
	samples.sort()
	draws.sort()
	var row: Dictionary={"phase":label,"screen_occlusion":occlusion,"frames":samples.size(),"p50_ms":samples[ceili(samples.size()*0.5)-1],"p95_ms":samples[ceili(samples.size()*0.95)-1],"draw_calls_median":draws[ceili(draws.size()*0.5)-1],"screen_hidden_peak":hidden_peak,"screen_pairs_peak":pairs_peak,"screen_cpu_peak_ms":float(occlusion_peak)/1000.0,"resident_peak":sections_peak,"actors_peak":actors_peak,"worker_peak_ms":world.stream.max_mesh_usec/1000.0,"publication_peak_ms":world.stream.max_publication_usec/1000.0,"native_jobs":world.stream.native_jobs,"native_direct_jobs":world.stream.native_packed_jobs,"gdscript_jobs":world.stream.gdscript_jobs,"position":str(game.hero.global_position),"city_view":publisher.city_view_active,"static_mib":Performance.get_monitor(Performance.MEMORY_STATIC)/1048576.0}
	for key: String in pass_samples:
		var values: Array=pass_samples[key]
		values.sort()
		row[key+"_median"]=values[ceili(values.size()*0.5)-1]
	row["p99_ms"]=samples[ceili(samples.size()*0.99)-1]
	row["max_ms"]=samples[-1]
	row["fps"]=float(samples.size())*1000000.0/float(previous-started)
	row.merge({"render_scale":root.scaling_3d_scale,"shadow_atlas_request":QUALITY.atlas_request(root),"camera_size":game.camera.size,"camera_far":game.camera.far,"shadow_mode":game.day_night.sunlight.directional_shadow_mode,"shadow_budget":game.shadow_light_budget,"sun_shadow":game.day_night.sunlight.shadow_enabled,"process_monitor_peak_ms":process_peak,"physics_monitor_peak_ms":physics_peak,"primitives_peak":primitives_peak})
	if world.lod_bridge!=null:
		var ls: Dictionary=world.lod_bridge.lod.stats()
		row.merge({"lod_camera_filtered":ls.camera_filtered,"lod_radius":ls.visual_radius,"lod_tiles_peak":lod_tiles_peak,"lod_pending_peak":lod_pending_peak,"lod_instances_peak":lod_instances_peak,"lod_build_peak_ms":ls.peak_build_usec/1000.0,"lod_worker_peak_ms":ls.worker_peak_usec/1000.0,"lod_publish_peak_ms":ls.publish_peak_usec/1000.0,"lod_async":ls.async_enabled,"lod_completed":ls.async_completed,"lod_discarded":ls.async_discarded})
	if publisher.city_view_active or world.is_underground(game.hero.global_position):
		var audit:=FLOOR_AUDIT.report(game)
		row["floor_audit"]=audit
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
	gateway_only=OS.get_environment("OUTPOST_GATEWAY_ONLY")=="1"
	quality_ablation=OS.get_environment("OUTPOST_GATEWAY_QUALITY_ABLATION")=="1"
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
	await sample(game,world,"gateway-cold" if gateway_only else "gateway",false)
	if gateway_only:
		check(world.lod_bridge!=null,"Missing gateway LOD bridge")
		if world.lod_bridge!=null:
			check(await wait_for(func(): return world.lod_bridge.lod.wanted_count()>0 and world.lod_bridge.lod.pending_count()==0 and int(world.lod_bridge.lod.stats().region_pending)==0 and world.stream.pending_meshes.is_empty(),90.0),"Gateway LOD did not settle")
		await sample(game,world,"gateway-settled",false)
		if quality_ablation and world.lod_bridge!=null:
			var lod: Node=world.lod_bridge.lod
			var original_budget: int=game.shadow_light_budget
			var original_radius: int=lod.visual_radius()
			game.shadow_light_budget=0
			await sample(game,world,"gateway-r5-no-shadows",false)
			game.shadow_light_budget=original_budget
			lod.set_visual_radius(3)
			await physics_frame
			await physics_frame
			check(await wait_for(func(): return lod.pending_count()==0 and int(lod.stats().region_pending)==0 and world.stream.pending_meshes.is_empty(),90.0),"Reduced LOD did not settle")
			check(lod.visible_cells().size()<=40,"Reduced quality exceeded tile budget")
			await sample(game,world,"gateway-r3-shadows",false)
			game.shadow_light_budget=0
			await sample(game,world,"gateway-r3-no-shadows",false)
			game.shadow_light_budget=original_budget
			lod.set_visual_radius(original_radius)
			await physics_frame
			await physics_frame
			check(await wait_for(func(): return lod.pending_count()==0 and int(lod.stats().region_pending)==0 and world.stream.pending_meshes.is_empty(),90.0),"Restored LOD did not settle")
			var sun: DirectionalLight3D=game.day_night.sunlight
			var previous_mode:=sun.directional_shadow_mode
			var previous_far: float=game.camera.far
			var previous_distance:=sun.directional_shadow_max_distance
			var previous_split:=sun.directional_shadow_split_1
			var previous_fade:=sun.directional_shadow_fade_start
			game.gameplay_camera_budget=true
			await sample(game,world,"gateway-gameplay-camera",false)
			CAMERA_BUDGET.apply_sun(sun,true)
			await sample(game,world,"gateway-gameplay-compact-shadows",false)
			# Keep the camera and shadow configuration identical. The only
			# policy change is distant visual proxy admission.
			var original_count: int=lod.wanted_count()
			world.lod_bridge.camera_budget_enabled=true
			await physics_frame
			await physics_frame
			check(await wait_for(func(): return lod.pending_count()==0 and int(lod.stats().region_pending)==0 and world.stream.pending_meshes.is_empty(),90.0),"Camera LOD did not settle")
			check(lod.wanted_count()<original_count and int(lod.stats().camera_filtered)>0,"Camera LOD did not reduce the plan")
			await sample(game,world,"gateway-gameplay-camera-lod",false)
			check(QUALITY.set_scale(root,75),"Scale 75")
			await sample(game,world,"gateway-render-scale75",false)
			check(QUALITY.set_scale(root,50),"Scale 50")
			await sample(game,world,"gateway-render-scale50",false)
			QUALITY.set_scale(root,100)
			check(QUALITY.set_atlas(root,1024),"Shadow atlas 1024")
			await sample(game,world,"gateway-shadow-atlas1024",false)
			QUALITY.set_atlas(root,0)
			world.lod_bridge.camera_budget_enabled=false
			game.gameplay_camera_budget=false
			game.camera.far=previous_far
			sun.directional_shadow_mode=previous_mode
			sun.directional_shadow_max_distance=previous_distance
			sun.directional_shadow_split_1=previous_split
			sun.directional_shadow_fade_start=previous_fade
		await finish(game)
		return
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
	await finish(game)

func finish(game: Node) -> void:
	var method:=RenderingServer.get_current_rendering_method()
	var report:=FileAccess.open(output+"/summary.json",FileAccess.WRITE)
	if report!=null:
		report.store_string(JSON.stringify({"renderer":method,"driver":RenderingServer.get_current_rendering_driver_name(),"adapter":RenderingServer.get_video_adapter_name(),"failures":failures,"phases":reports},"  "))
		report.close()
	else: check(false,"Summary write failed")
	game.queue_free()
	await process_frame
	print("LIVE CITY BENCH RESULT: %d failures | %d phases" % [failures,reports.size()])
	quit(1 if failures else 0)
