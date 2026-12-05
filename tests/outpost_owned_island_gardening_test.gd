extends SceneTree
## Use a COPY of the existing isolated recovery-v2 checkpoint, after
## successful original single-owner exchange. Never run on a real slot.
## First run -- plant; second independent launch -- reload.
const PROGRESS=preload("res://scripts/world/continental_progress.gd")
const RES=preload("res://scripts/world/island_ownership_reservations.gd")
const STORE=preload("res://scripts/world/voxel_section_store.gd")
const PATH:="user://recovery-v2-player.json"
var game
var world
var island
var garden

func _initialize()->void:
	OS.set_environment("OUTPOST_GARDENING","1")
	OS.set_environment("OUTPOST_REGIONAL_SAVES","1")
	OS.set_environment("OUTPOST_NATIVE_SECTION_COLLISION","1")
	OS.set_environment("OUTPOST_RECOVERY_RELEASE","1")
	OS.unset_environment("OUTPOST_SURFACE_EXCHANGE")
	root.set_meta("outpost_classic_restoration",true)
	root.set_meta("outpost_new_adventure",false)
	call_deferred("_run")

func fail(message:String)->void:
	push_error("OWNED ISLAND GARDEN: "+message)
	quit(1)

func wait_until(predicate:Callable,seconds:float=120.0)->bool:
	var deadline:=Time.get_ticks_msec()+int(seconds*1000.0)
	while Time.get_ticks_msec()<deadline:
		if predicate.call(): return true
		await physics_frame
	return false

func floor_is(p:Vector3i,expected:float)->bool:
	var at:Vector3=world.scene_position(Vector3(p)+Vector3(0.5,expected-p.y,0.5))
	var hit:=root.world_3d.direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(at+Vector3.UP*0.4,at-Vector3.UP*0.4,1,[game.hero.get_rid()]))
	return not hit.is_empty() and absf(hit.position.y-at.y)<0.002 and hit.collider.get_meta("physical_voxel_section",false)

func _near_owner(area:Rect2i)->bool:
	# Known first-owner trial approach from the existing recovery fixture.
	# Do not force the player transform or waive the movement admission.
	var x:=area.position.x-4
	var z:=area.position.y+6
	var h:int=island.terrain.height_at(x,z)
	if not world.queue_teleport(Vector3(x+0.5,h+0.1,z+0.5)): return false
	if not await wait_until(func()->bool: return not world.pending_teleport.is_finite() and world.island_recovery_native_ready): return false
	return area.grow(8).has_point(Vector2i(floori(world.hero_world_position().x),floori(world.hero_world_position().z)))

func _approach_plot(p:Vector3i)->bool:
	for d:Vector2i in [Vector2i.LEFT,Vector2i.RIGHT,Vector2i.UP,Vector2i.DOWN]:
		var q:=Vector2i(p.x,p.z)+d*3
		var h:int=island.terrain.height_at(q.x,q.y)
		if absf(float(h)-float(p.y+1))>1.0 or h<=island.terrain.SEA_LEVEL or island.terrain.caves.has_cave(q.x,q.y): continue
		if not game.prop_placement.available(Vector3(q.x+0.5,h,q.y+0.5),0.7): continue
		if not world.queue_teleport(Vector3(q.x+0.5,h+0.08,q.y+0.5)): continue
		if not await wait_until(func()->bool: return not world.pending_teleport.is_finite(),30.0): continue
		for tick:int in range(4): await physics_frame
		if not garden._probe(p,"plant").is_empty(): return true
	return false

func _run()->void:
	var before:=PROGRESS.load_progress(PATH)
	var ownership:=RES.decode(before.get("island_ownership"))
	if not ownership.ok or ownership.areas.size()!=1 or not before.get("island_ownership",{}).get("surface_trial",false):
		fail("Copy a genuine accepted first-owner recovery checkpoint first"); return
	var reload:bool="reload" in OS.get_cmdline_user_args()
	if not reload and before.get("gardening",{}).get("plots",[]).size()>0:
		fail("Plant run requires an isolated slot with no prior plots"); return
	var area:Rect2i=ownership.areas[0]
	game=load("res://scenes/main.tscn").instantiate()
	game.save_path=PATH
	game.get_node("Dungeons").save_path="user://recovery-v2-dungeons.json"
	root.add_child(game)
	if game.gardening_invalid or not game.island_recovery_validated or not is_instance_valid(game.gardening):
		fail("Owned garden state or topology rejected at startup"); return
	world=game.terrain_surface.continental_world
	island=game.terrain_surface.archipelago
	garden=game.gardening
	if not await wait_until(func()->bool: return not world.pending_teleport.is_finite(),180):
		fail("Initial travel unavailable"); return
	if not await _near_owner(area):
		fail("Existing owner recovery did not reopen at its real approach"); return
	if not world.island_recovery_collision_complete():
		fail("Owned collision receipt failed"); return
	var p:=Vector3i.ZERO
	if reload:
		if garden.state.rows.size()!=1:
			fail("Expected exactly one saved plot"); return
		p=garden.state.rows.keys()[0]
		if garden.state.rows[p].crop!="berry" or int(game.inventory.get("berry_seeds",0))!=0:
			fail("Saved seed/crop checkpoint differs"); return
		if not floor_is(p,p.y+0.9) or world.stream.surface_shape(p) not in ["soil_dry","soil_moist"]:
			fail("Recovered physical soil differs"); return
		var key:=STORE.section_of(p)
		if not world.stream.island_garden_collision_current(key):
			fail("Recovered shaped island receipt unavailable"); return
		if not await _approach_plot(p):
			fail("Could not approach saved plot through actual owner"); return
		print("OWNED ISLAND GARDEN PASS reload ",p)
	else:
		var roads:Dictionary=island.terrain.planned_roads.duplicate(true)
		var cave_floors:Dictionary=island.terrain.caves.floors.duplicate(true)
		var chosen:=false
		# Only existing naturally eligible grass cells. No generator
		# edits, prop deletion, castle or cave exceptions for this test.
		var candidates:Array[Vector3i]=[]
		for z:int in range(area.position.y+2,area.end.y-2):
			for x:int in range(area.position.x+2,area.end.x-2):
				var q:=Vector3i(x,island.terrain.height_at(x,z)-1,z)
				if garden._island_saved_cell(q) and game.prop_placement.available(Vector3(q)+Vector3.ONE*0.5,0.4):
					candidates.append(q)
		candidates.sort_custom(func(a:Vector3i,b:Vector3i)->bool:
			return Vector3(a).distance_squared_to(world.hero_world_position())<Vector3(b).distance_squared_to(world.hero_world_position()))
		for i:int in range(mini(12,candidates.size())):
			p=candidates[i]
			if await _approach_plot(p) and not garden._probe(p,"till").is_empty():
				chosen=true
				break
		if not chosen:
			fail("No eligible reachable original island grass found; inspect actual terrain/fixture"); return
		game.inventory["hoe"]=1
		game.inventory["berry_seeds"]=1
		if not game.select_quick_tool("hoe"):
			fail("Existing hoe slot failed"); return
		if not garden.request([p],"till",""):
			fail("Guarded island till refused"); return
		if not await wait_until(func()->bool: return garden.state.rows.has(p) and not garden.busy()):
			fail("Island till did not publish/checkpoint"); return
		if not floor_is(p,p.y+0.9):
			fail("Island soil floor remained full-height"); return
		if not garden.request([p],"plant","berry_seeds") or int(game.inventory.get("berry_seeds",0))!=0:
			fail("Plant did not debit exactly one seed"); return
		if garden.state.rows[p].crop!="berry" or not game._save(false):
			fail("Crop or combined checkpoint missing"); return
		if island.terrain.planned_roads!=roads or island.terrain.caves.floors!=cave_floors or island.owned_areas!=ownership.areas:
			fail("Gardening changed original roads, caves or ownership"); return
		var saved:=PROGRESS.load_progress(PATH)
		if saved.get("island_ownership")!=before.get("island_ownership") or int(saved.inventory.berry_seeds)!=0 or saved.get("gardening",{}).get("plots",[]).size()!=1:
			fail("Shared checkpoint diverged"); return
		print("OWNED ISLAND GARDEN PASS plant ",p)
	game.queue_free()
	await process_frame
	quit(0)
