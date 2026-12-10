extends SceneTree
## Actual RPG and original seeded site. No synthetic tunnel, fake collider
## or direct hero movement. Initial arrival uses the production site command;
## subsequent descent and return use the existing click/tap route planner.
const PATH:="user://phase5e-settlement-player.json"
const STORE=preload("res://scripts/world/voxel_section_store.gd")
const PROGRESS=preload("res://scripts/world/continental_progress.gd")
const LOGICAL=preload("res://scripts/world/logical_world_coordinates.gd")
var game:Node
var world
var args:PackedStringArray

func _initialize()->void:
	args=OS.get_cmdline_user_args()
	OS.set_environment("OUTPOST_REGIONAL_SAVES","1")
	OS.set_environment("OUTPOST_NATIVE_SECTION_COLLISION","1")
	OS.set_environment("OUTPOST_GOBLIN_ENCOUNTERS","1" if "population" in args else "0")
	root.set_meta("outpost_classic_restoration",true)
	root.set_meta("outpost_new_adventure",not ("resume" in args))
	call_deferred("_run")

func fail(message:String)->void:
	push_error("PHASE5E LIVE: "+message)
	quit(1)

func feet(cell:Vector3i)->Vector3:
	return Vector3(cell)+Vector3(0.5,0.05,0.5)

func floor_ready(cell:Vector3i)->bool:
	if not world.native_navigation_cell_ready(cell): return false
	var at:Vector3=world.scene_position(feet(cell))
	var ray:=PhysicsRayQueryParameters3D.create(at+Vector3.UP*0.5,at-Vector3.UP*0.3,1,[game.hero.get_rid()])
	var hit:=root.world_3d.direct_space_state.intersect_ray(ray)
	return not hit.is_empty() and hit.collider.get_meta("physical_voxel_section",false) and hit.collider.get_meta("voxel_tools_collision",false) and absf(hit.position.y-at.y)<0.12

func await_floor(cell:Vector3i,seconds:float)->bool:
	var deadline:=Time.get_ticks_msec()+int(seconds*1000)
	while Time.get_ticks_msec()<deadline:
		await physics_frame
		if world.stream.visible_sections.size()>world.stream.MAX_VISIBLE: return false
		if not world.pending_teleport.is_finite() and game.hero.is_on_floor() and world.hero_world_position().distance_to(feet(cell))<0.35 and floor_ready(cell): return true
	return false

func walk_to(cell:Vector3i)->bool:
	var deadline:=Time.get_ticks_msec()+30000
	var next_report:=Time.get_ticks_msec()
	var planned:=false
	print("PHASE5E WALK REQUEST from=",world.hero_world_position()," target=",cell)
	while Time.get_ticks_msec()<deadline:
		if world.hero_world_position().distance_to(feet(cell))<0.35 and game.hero.is_on_floor() and floor_ready(cell): return true
		if world.stream.visible_sections.size()>world.stream.MAX_VISIBLE: return false
		if Time.get_ticks_msec()>=next_report:
			next_report=Time.get_ticks_msec()+1000
			var at:Vector3=world.hero_world_position()
			var current:=Vector3i(floori(at.x),floori(at.y+0.15),floori(at.z))
			var contacts:Array=[]
			for i:int in range(game.hero.get_slide_collision_count()):
				var hit:KinematicCollision3D=game.hero.get_slide_collision(i)
				contacts.append([str(hit.get_collider()),hit.get_normal(),world.world_position(hit.get_position())])
			print("PHASE5E ROUTE state at=",at," current=",current," goal=",cell," current_ready=",world.native_navigation_cell_ready(current)," goal_ready=",world.native_navigation_cell_ready(cell)," on_floor=",game.hero.is_on_floor()," native=",game.hero.native_path_navigation," blocked=",game.hero.native_path_blocked," waypoint=",world.world_position(game.hero.interaction_target)," navigating=",game.controls.navigating," planned=",planned," age=",game.controls.route_age," stalled=",game.controls.stalled," visible=",world.stream.visible_sections.size()," prefetch=",world.site_prefetch.size()," admission_wait=",Engine.get_physics_frames()-world.movement_wait_frame," contacts=",contacts)
		if not game.controls.navigating:
			# Same new-command lifecycle as primary_at; don't inherit a
			# completed route's elapsed time or selected interaction target.
			game.controls.cancel()
			game.controls.destination=world.scene_position(feet(cell))
			planned=game.controls._plan(0.0)
			# Wait for the actual physical window; do not force admission or
			# assign position when a planned edge has not published yet.
			await create_timer(0.35).timeout
		else: await physics_frame
	return false

# Read the durable v6 checkpoint, not just the in-memory safe cell.
func checkpoint_matches(cell:Vector3i)->bool:
	# The public loader normalizes v6 to its legacy v5 in-memory API.
	# Verify primary disk envelope separately and validate referenced pages.
	var raw:Variant=JSON.parse_string(FileAccess.get_file_as_string(PATH))
	if not raw is Dictionary or int(raw.get("version",0))!=6 or not raw.has("player_voxel_region_manifest") or raw.has("player_voxel_edits"):
		print("PHASE5E CHECKPOINT invalid primary v6 envelope")
		return false
	var data:Dictionary=PROGRESS.load_progress(PATH,false)
	var expected:Array=LOGICAL.encode_cell([cell.x,cell.y,cell.z])
	var exact:Dictionary=LOGICAL.decode_position(data.get("mainland_logical_position"))
	var ok:bool=int(data.get("version",0))==5 and data.get("player_voxel_region_manifest")==raw.player_voxel_region_manifest and data.get("mainland_surface_cell")==expected and raw.get("mainland_surface_cell")==expected and data.get("mainland_logical_position")==raw.get("mainland_logical_position") and exact.get("cell")==[cell.x,cell.y,cell.z]
	if not ok:
		print("PHASE5E CHECKPOINT expected=",expected," raw cell=",raw.get("mainland_surface_cell")," loaded cell=",data.get("mainland_surface_cell")," exact=",exact," loaded version=",data.get("version"))
	return ok

func walk_return(route:Array)->bool:
	for i:int in range(route.size()-2,-1,-4):
		if not await walk_to(route[i]):
			fail("physical return blocked at index %d cell %s"%[i,str(route[i])]); return false
	if not await walk_to(route[0]):
		fail("exterior return failed"); return false
	return true

func _run()->void:
	if not ("resume" in args) and FileAccess.file_exists(PATH):
		fail("use a fresh isolated APPDATA for a new run"); return
	if "resume" in args and not FileAccess.file_exists(PATH):
		fail("resume requires the actual full-descent checkpoint"); return
	game=load("res://scenes/main.tscn").instantiate()
	game.save_path=PATH
	game.get_node("Dungeons").save_path="user://phase5e-settlement-dungeons.json"
	root.add_child(game)
	world=game.terrain_surface.continental_world
	if not is_instance_valid(world) or not world.initialized:
		fail("actual restoration world unavailable"); return
	world._start_site_plan()
	var deadline:=Time.get_ticks_msec()+180000
	while Time.get_ticks_msec()<deadline and (world.site_access.is_empty() or world.pending_teleport.is_finite() or not world.terrain.initial_generation_complete()):
		await physics_frame
	if world.site_access.is_empty():
		fail("original settlement manifest unavailable"); return
	var access:Dictionary=world.site_access
	print("PHASE5E ACCESS ",world.settlement_access_status())
	if not access.gateway_valid or access.invalid_edge>=0 or access.approach.is_empty():
		fail("original terrain lacks validated exterior-to-keep route"); return
	if "resume" in args:
		if not checkpoint_matches(access.keep):
			fail("durable keep checkpoint does not contain the exact regional cell"); return
		if not await await_floor(access.keep,60.0):
			fail("saved physical city floor not recovered"); return
		print("PHASE5E RESUME PASS")
		if "return" in args:
			if not await walk_return(access.route): return
			if not game._save() or not checkpoint_matches(access.route.front()):
				fail("exterior return checkpoint failed"); return
			print("PHASE5E RETURN PASS ",access.route.size()," cells")
		quit(0)
		return
	if "population" in args:
		world.request_site_destination(".city")
		if not await await_floor(access.keep,120.0):
			fail("keep arrival failed"); return
		deadline=Time.get_ticks_msec()+60000
		while Time.get_ticks_msec()<deadline:
			await physics_frame
			var pop:Variant=world.encounters.population
			if not is_instance_valid(pop) or pop.actors.is_empty(): continue
			var count:=0
			for actor in pop.actors.values():
				if not is_instance_valid(actor) or not actor.admitted or not actor.alive: continue
				if not world.npc_sections.has(actor.get_instance_id()):
					fail("resident lacks actual section reservation"); return
				for section:Vector3i in world.npc_sections[actor.get_instance_id()].values():
					if not world.stream.is_physics_ready(section):
						fail("resident admitted without physical section"); return
				count+=1
			if count>0:
				print("PHASE5E POPULATION PASS ",count)
				quit(0)
				return
		fail("no original live inhabitants admitted"); return
	world.request_site_destination(".city-approach")
	if not await await_floor(access.approach.front(),120.0):
		fail("verified exterior arrival failed"); return
	var route:Array=access.route
	var end:int=route.size()-1 if "full" in args else mini(route.size()-1,access.approach.size()+24)
	for i:int in range(1,end+1,4):
		if not await walk_to(route[i]):
			fail("physical route blocked at index %d, cell %s" % [i,str(route[i])]); return
	if not await walk_to(route[end]):
		fail("final route cell unreachable"); return
	if "full" in args:
		if not game._save() or not checkpoint_matches(access.keep):
			fail("keep regional checkpoint failed"); return
		print("PHASE5E FULL DESCENT PASS ",route.size()," cells")
		if "return" in args:
			if not await walk_return(route): return
			if not game._save() or not checkpoint_matches(route.front()):
				fail("exterior return checkpoint failed"); return
			print("PHASE5E RETURN PASS ",route.size()," cells")
	print("PHASE5E WALK PASS ",end,"/",route.size()-1)
	quit(0)
