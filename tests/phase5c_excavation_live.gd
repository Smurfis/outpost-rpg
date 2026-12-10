extends SceneTree
## Actual RPG, isolated save and original regional page cache. The starting
## room is fixture-only occupancy; ALL tested removal/placement goes through
## the live building transaction (including inventory, drops and tool wear).
const STORE=preload("res://scripts/world/voxel_section_store.gd")
const POLICY=preload("res://scripts/world/underground_excavation_policy.gd")
const LOGICAL=preload("res://scripts/world/logical_world_coordinates.gd")
const PATH:="user://phase5c-excavation-player.json"
const ORACLE:="user://phase5c-excavation-oracle.json"
var game:Node
var world
var args:PackedStringArray

func _initialize()->void:
	args=OS.get_cmdline_user_args()
	OS.set_environment("OUTPOST_REGIONAL_SAVES","1")
	OS.set_environment("OUTPOST_DEEP_EXCAVATION","1")
	OS.set_environment("OUTPOST_NATIVE_SECTION_COLLISION","1")
	# Excavation must work without the optional encounter controller.
	OS.set_environment("OUTPOST_GOBLIN_ENCOUNTERS","0")
	root.set_meta("outpost_classic_restoration",true)
	root.set_meta("outpost_new_adventure","prepare" in args)
	call_deferred("_run")

func fail(message:String)->void:
	push_error("PHASE5C LIVE: "+message)
	quit(1)

func total()->int:
	var n:int=int(game.inventory.get("stone",0))
	for row in game.building.drops.stacks:
		if row.item=="stone": n+=int(row.amount)
	return n

func wait_arrival(foot:Vector3i)->bool:
	var deadline:=Time.get_ticks_msec()+120000
	var at:=Vector3(foot)+Vector3(0.5,0.05,0.5)
	while Time.get_ticks_msec()<deadline:
		await physics_frame
		if not world.pending_teleport.is_finite() and world.hero_world_position().distance_to(at)<0.3 and game.hero.is_on_floor(): return true
	return false

func wait_halo(cell:Vector3i)->bool:
	var deadline:=Time.get_ticks_msec()+60000
	while Time.get_ticks_msec()<deadline:
		await physics_frame
		if world._request_sections(POLICY.halo(cell)): return true
	return false

func write_oracle(data:Dictionary)->bool:
	var f:=FileAccess.open(ORACLE,FileAccess.WRITE)
	if f==null: return false
	f.store_string(JSON.stringify(data))
	f.close()
	return true

func select_room()->Dictionary:
	# Test a signed section seam; don't alter seeded terrain or authored city.
	for z:int in range(-512,1008,32):
		for x:int in range(-1008,1008,16):
			if not world.contains(x,z) or world.surface_y_at(x,z)<13: continue
			var low:=128
			var high:=-128
			var allowed:=true
			for dz:int in range(-2,3):
				for dx:int in range(-4,2):
					var p:=Vector3i(x+dx,0,z+dz)
					if not world.contains(p.x,p.z) or world.underground_region(Vector3(p)) or world.source.camp_overlaps(p.x,p.z,2): allowed=false
					var h:int=floori(world.surface_y_at(p.x,p.z))
					low=mini(low,h)
					high=maxi(high,h)
			if not allowed or low<13 or high-low>4: continue
			var foot:=Vector3i(x-2,low-10,z)
			var cell:=Vector3i(x,foot.y+1,z)
			return {"foot":foot,"cell":cell}
	return {}

func seed_room(foot:Vector3i)->bool:
	var cache=world.stream.region_cache
	var store:STORE=world.stream.streamer.world.voxels
	var columns:Dictionary={}
	for dz:int in range(-1,2):
		for dx:int in range(-1,2):
			for dy:int in range(0,3):
				var p:=foot+Vector3i(dx,dy,dz)
				var section:=STORE.section_of(p)
				columns[STORE.section_key(section.x,section.y,section.z)]=[section.x,section.y,section.z]
	if not cache.ensure_sections(columns.values()): return false
	# set_edit compares against generated base occupancy. Generate the
	# fixture's real rock first or an air edit on unknown space is erased.
	for coords:Array in columns.values():
		world.stream.streamer.world.ensure_section_xyz(coords[0],coords[1],coords[2])
	for dz:int in range(-1,2):
		for dx:int in range(-1,2):
			for dy:int in range(0,3):
				var p:=foot+Vector3i(dx,dy,dz)
				if not store.set_edit(p,0): return false
				cache.mark_cell(p.x,p.z)
	return true

func native_face(cell:Vector3i,solid:bool)->bool:
	var ray_start:Vector3=game.hero.global_position+Vector3.UP*0.9
	var ray_end:Vector3=world.scene_position(Vector3(cell)+Vector3.ONE*0.5)
	var ray:=PhysicsRayQueryParameters3D.create(ray_start,ray_end,1,[game.hero.get_rid()])
	var hit:=root.world_3d.direct_space_state.intersect_ray(ray)
	if not solid: return hit.is_empty()
	if hit.is_empty() or not hit.collider.get_meta("voxel_tools_collision",false): return false
	var face:=preload("res://scripts/world/voxel_build_target.gd").from_face(world.world_position(hit.position),hit.normal)
	return not face.is_empty() and face.cell==cell

func _run()->void:
	if "prepare" in args and FileAccess.file_exists(PATH):
		fail("use a fresh isolated APPDATA directory for prepare"); return
	game=load("res://scenes/main.tscn").instantiate()
	game.save_path=PATH
	game.get_node("Dungeons").save_path="user://phase5c-excavation-dungeons.json"
	root.add_child(game)
	world=game.terrain_surface.continental_world
	if not is_instance_valid(world) or world.stream.region_cache==null:
		fail("regional RPG initialization failed"); return
	var oracle:Dictionary={}
	var cell:Vector3i
	var foot:Vector3i
	if "prepare" in args:
		# New-game washed-ashore travel is intentionally preserved. The
		# real checkpoint must reject pending travel; wait for admission
		# rather than forcing a save or replacing the startup destination.
		var startup_deadline:=Time.get_ticks_msec()+120000
		while (game.travel_pending() or not game.terrain_surface.initial_generation_complete()) and Time.get_ticks_msec()<startup_deadline:
			await physics_frame
		if game.travel_pending() or not game.terrain_surface.initial_generation_complete():
			fail("startup admission did not complete before excavation fixture: "+world.arrival_status()); return
		var room:=select_room()
		if room.is_empty():
			fail("no dry signed seam in seeded search; inspect test bounds"); return
		cell=room.cell
		foot=room.foot
		if not seed_room(foot):
			fail("fixture could not seed isolated regional edit page"); return
		if not game._save(false):
			fail("fixture baseline checkpoint rejected: travel=%s edit_rejected=%s owner_invalid=%s staged=%s"%[str(game.travel_pending()),str(world.edit_checkpoint_rejected),str(game.island_recovery_invalid),str(not world.stream.staged_edit.is_empty())]); return
		if not world.queue_saved_surface_cell(LOGICAL.encode_cell([foot.x,foot.y,foot.z])):
			fail("fixture cave arrival rejected"); return
	else:
		var raw:Variant=JSON.parse_string(FileAccess.get_file_as_string(ORACLE))
		if not raw is Dictionary:
			fail("missing isolated fixture oracle"); return
		oracle=raw
		cell=Vector3i(int(oracle.cell[0]),int(oracle.cell[1]),int(oracle.cell[2]))
		foot=Vector3i(int(oracle.foot[0]),int(oracle.foot[1]),int(oracle.foot[2]))
	if not await wait_arrival(foot):
		fail("actual saved cave arrival failed: target=%s actual=%s %s"%[str(foot),str(world.hero_world_position()),world.arrival_status()]); return
	if not await wait_halo(cell):
		fail("physical edit halo not ready"); return
	var store:STORE=world.stream.streamer.world.voxels
	game.building.enabled=true
	game.building.selected_item="stone"
	if "prepare" in args:
		game.inventory.stone=3
		game.inventory.pickaxe=1
		game.equipment.tool_mining="pickaxe"
		game.construction_tool_condition["pickaxe"]=3
		if store.voxel_at(cell)!=3 or not native_face(cell,true):
			fail("fixture wall lacks real native rock face"); return
		if not game._save() or not write_oracle({"cell":[cell.x,cell.y,cell.z],"foot":[foot.x,foot.y,foot.z],"voxel":3,"total":total(),"wear":game.construction_tool_remaining("pickaxe")}):
			fail("fixture baseline checkpoint failed"); return
		print("PHASE5C PREPARE PASS ",cell)
		quit(0)
		return
	if "navigate" in args:
		await _navigation_case(foot)
		return
	if "stations" in args:
		await _station_case(foot)
		return
	var placing:bool="place" in args
	var material:int=3 if placing else 0
	var after:bool="after" in args
	if "verify" in args:
		var expected:int=int(oracle.total)+(-1 if placing else 1) if after else int(oracle.total)
		if store.voxel_at(cell)!=(material if after else int(oracle.voxel)) or total()!=expected or game.construction_tool_remaining("pickaxe")!=int(oracle.wear)-(1 if after and not placing else 0):
			fail("restart terrain/inventory/drop/wear divergence"); return
		if not native_face(cell,store.voxel_at(cell)!=0):
			fail("reloaded actual collider disagrees with edit"); return
		print("PHASE5C VERIFY PASS ",args)
		quit(0)
		return
	if store.voxel_at(cell)!=(0 if placing else 3):
		fail("wrong starting voxel for requested operation"); return
	# Refresh both the in-memory and durable baseline for each operation.
	# Placement follows a committed break; the prior oracle is stale.
	oracle={"cell":[cell.x,cell.y,cell.z],"foot":[foot.x,foot.y,foot.z],"voxel":store.voxel_at(cell),"total":total(),"wear":game.construction_tool_remaining("pickaxe")}
	if not game._save() or not write_oracle(oracle):
		fail("pre-edit checkpoint failed"); return
	OS.set_environment("OUTPOST_DEEP_EXCAVATION","0")
	if game.building._request_terrain(cell,material,"stone"):
		fail("flag-off deep edit unexpectedly admitted"); return
	OS.set_environment("OUTPOST_DEEP_EXCAVATION","1")
	if "published" in args:
		world.stream.edit_published.connect(func(_p,_id):
			if game._save(false):
				fail("partial publication saved"); return
			print("PHASE5C INJECTED PUBLISHED TERMINATION")
			OS.kill(OS.get_process_id()),CONNECT_ONE_SHOT)
	if not game.building._request_terrain(cell,material,"stone",false,"" if placing else "pickaxe"):
		fail("live underground construction transaction rejected"); return
	if "timeout" in args:
		world.stream.staged_edit.deadline_msec=Time.get_ticks_msec()-1
		var abort_deadline:=Time.get_ticks_msec()+30000
		while Time.get_ticks_msec()<abort_deadline:
			await physics_frame
			if game.building.pending_terrain.is_empty(): break
		if not game.building.pending_terrain.is_empty() or not world.stream.staged_edit.is_empty() or store.voxel_at(cell)!=int(oracle.voxel) or total()!=int(oracle.total) or game.construction_tool_remaining("pickaxe")!=int(oracle.wear):
			fail("timed-out transaction mismatch: pending=%s staged=%s voxel=%d/%d total=%d/%d wear=%d/%d"%[str(not game.building.pending_terrain.is_empty()),str(not world.stream.staged_edit.is_empty()),store.voxel_at(cell),int(oracle.voxel),total(),int(oracle.total),game.construction_tool_remaining("pickaxe"),int(oracle.wear)]); return
		if not await wait_halo(cell) or not native_face(cell,int(oracle.voxel)!=0):
			fail("timeout failed to restore original physical terrain"); return
		print("PHASE5C TIMEOUT PASS ",args)
		quit(0)
		return
	if "staged" in args:
		if game._save(false):
			fail("staged transaction saved"); return
		print("PHASE5C INJECTED STAGED TERMINATION")
		OS.kill(OS.get_process_id())
		return
	var deadline:=Time.get_ticks_msec()+60000
	while Time.get_ticks_msec()<deadline:
		await physics_frame
		if game.building.pending_terrain.is_empty(): break
	if store.voxel_at(cell)!=material or total()!=int(oracle.total)+(-1 if placing else 1) or game.construction_tool_remaining("pickaxe")!=int(oracle.wear)-(0 if placing else 1):
		fail("committed terrain/inventory/drop/wear mismatch"); return
	if not await wait_halo(cell) or not native_face(cell,placing):
		fail("committed native collider mismatch"); return
	if not game._save():
		fail("post-edit checkpoint failed"); return
	print("PHASE5C COMMIT PASS ",args)
	if after:
		OS.kill(OS.get_process_id())
		return
	quit(0)

# Reuse the isolated dry native room from prepare. Actual movement uses
# the same control planner as both mouse and touch; no position teleport
# between waypoints. Block the clicked floor after accepting the route.
func _navigation_case(foot:Vector3i)->void:
	var target_cell:=foot+Vector3i.RIGHT
	var target:Vector3=world.scene_position(Vector3(target_cell)+Vector3(0.5,0.0,0.5))
	game.controls.cancel()
	game.controls.destination=target
	if not game.controls._plan(0.0) or not game.hero.native_path_navigation:
		fail("native underground route rejected"); return
	if not game.building._request_terrain(target_cell,3,"stone"):
		fail("live route obstruction could not be staged"); return
	var deadline:=Time.get_ticks_msec()+30000
	while Time.get_ticks_msec()<deadline:
		await physics_frame
		if game.building.pending_terrain.is_empty() and not game.controls.navigating: break
	var store:STORE=world.stream.streamer.world.voxels
	if game.controls.navigating or store.voxel_at(target_cell)!=3:
		fail("blocked route failed to stop with committed construction"); return
	if world.hero_world_position().distance_to(Vector3(foot)+Vector3(0.5,0.05,0.5))>0.6:
		fail("player advanced into invalidated route"); return
	if not await wait_halo(target_cell):
		fail("blocked route physical halo unavailable"); return
	# Use a different reachable floor to prove continued real movement
	# without requiring a test-only bypass of conservative support checks.
	var alternative:=foot+Vector3i.BACK
	game.controls.destination=world.scene_position(Vector3(alternative)+Vector3(0.5,0,0.5))
	if not game.controls._plan(0.0):
		fail("alternate native floor route rejected"); return
	deadline=Time.get_ticks_msec()+15000
	while Time.get_ticks_msec()<deadline:
		await physics_frame
		if not game.controls.navigating: break
	if game.controls.navigating or world.hero_world_position().distance_to(Vector3(alternative)+Vector3(0.5,0,0.5))>0.35 or not game.hero.is_on_floor():
		fail("actual alternate route traversal failed"); return
	print("PHASE5D LIVE NAVIGATION PASS")
	quit(0)

# Use the actual restored RPG and committed dry room from prepare.
# A fixture-only station identity lets us move the interactable without
# rewriting the original castle or its station geometry/save positions.
class StationProbe extends Node3D:
	var station_id: String="workbench"

func _station_case(foot:Vector3i)->void:
	var station:=StationProbe.new()
	game.add_child(station)
	station.add_to_group("stations")
	game.stations["workbench"]=station
	var logical:=Vector3(foot)+Vector3(0.5,0.05,0.5)
	# Directly overhead: X/Z alone used to admit this station.
	var above:=logical+Vector3.UP*4.0
	station.global_position=world.scene_position(above)
	game.station_positions["workbench"]=above
	await physics_frame
	if game.target_in_range(station) or game.near_station("workbench"):
		fail("overhead station admitted from underground"); return
	# The original prepared room is three cells wide. Its adjacent
	# unexcavated wall is real native collision, not a mock ray.
	var behind:=logical+Vector3.RIGHT*2.0
	station.global_position=world.scene_position(behind)
	game.station_positions["workbench"]=behind
	await physics_frame
	if game.target_in_range(station) or game.near_station("workbench"):
		fail("wall-obstructed station admitted"); return
	# Move the fixture onto an open floor in the same dry room.
	var reachable:=logical+Vector3.BACK
	station.global_position=world.scene_position(reachable)
	game.station_positions["workbench"]=reachable
	await physics_frame
	if not game.target_in_range(station) or not game.near_station("workbench"):
		fail("reachable native station rejected"); return
	game.building.set_enabled(false)
	if not game.visit_crafting_station("workbench"):
		fail("native station visit rejected"); return
	var deadline:=Time.get_ticks_msec()+5000
	while Time.get_ticks_msec()<deadline and not game.menu.visible:
		await physics_frame
	if not game.menu.visible:
		fail("shared native station approach failed to open crafting"); return
	print("PHASE6 STATION PASS")
	quit(0)
