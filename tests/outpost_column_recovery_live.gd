extends SceneTree
## Run only in the isolated recovery-v2 APPDATA after its actual first-owner
## exchange. For a two-owner test, use the explicit staged GM acquisition
## on that same isolated slot and continue after the committed restart.
const PROGRESS=preload("res://scripts/world/continental_progress.gd")
const RES=preload("res://scripts/world/island_ownership_reservations.gd")
const GM=preload("res://scripts/debug/gm_commands.gd")
const PATH:="user://recovery-v2-player.json"

func _initialize()->void:
	OS.set_environment("OUTPOST_REGIONAL_SAVES","1")
	OS.set_environment("OUTPOST_NATIVE_SECTION_COLLISION","1")
	OS.set_environment("OUTPOST_MULTI_OWNER_STREAMING","1")
	if "blocked" in OS.get_cmdline_user_args(): OS.set_environment("OUTPOST_MULTI_OWNER_STREAMING","0")
	if "cave" in OS.get_cmdline_user_args():
		# The disposable permit must already exist; never manufacture it
		# on a prepared adventure slot. This lane is recovery, not acquisition.
		OS.set_environment("OUTPOST_DURABLE_CAVE_PREVIEW","1")
		OS.set_environment("OUTPOST_NATIVE_CAVE_PRESENTATION","1")
	if "relocate" in OS.get_cmdline_user_args() or "relocate_only" in OS.get_cmdline_user_args(): OS.set_environment("OUTPOST_FLOATING_ORIGIN","1")
	root.set_meta("outpost_classic_restoration",true)
	root.set_meta("outpost_new_adventure",false)
	call_deferred("_run")

func _wait(predicate:Callable,seconds:float=180.0)->bool:
	var deadline:=Time.get_ticks_msec()+int(seconds*1000.0)
	while Time.get_ticks_msec()<deadline:
		if predicate.call(): return true
		await physics_frame
	return false

func _fail(reason:String)->void:
	push_error("LIVE COLUMN RECOVERY: "+reason)
	quit(1)

func _run()->void:
	var checkpoint:=PROGRESS.load_progress(PATH,false)
	var owner:=RES.decode(checkpoint.get("island_ownership"))
	if not owner.ok or owner.areas.is_empty() or not PROGRESS.ownership_pending_or_committed(PATH):
		_fail("Prepare the actual isolated exchange checkpoint first"); return
	var multi:bool="multi" in OS.get_cmdline_user_args()
	if multi and owner.areas.size()<2:
		_fail("Prepare a second committed owner using the staged handoff"); return
	var blocked:bool="blocked" in OS.get_cmdline_user_args()
	if blocked and owner.areas.size()<2:
		_fail("Blocked startup lane requires a committed multi-owner slot"); return
	var before:=FileAccess.get_file_as_string(PATH)
	var game=load("res://scenes/main.tscn").instantiate()
	game.save_path=PATH
	game.get_node("Dungeons").save_path="user://recovery-v2-dungeons.json"
	root.add_child(game)
	if blocked:
		if not game.island_recovery_invalid or is_instance_valid(game.terrain_surface) or FileAccess.get_file_as_string(PATH)!=before:
			_fail("Flag-off multi-owner startup was not closed"); return
		print("LIVE MULTI OWNER BLOCKED PASS")
		game.queue_free()
		await process_frame
		quit(0)
		return
	if game.island_recovery_invalid or not game.island_recovery_validated:
		_fail("Startup did not validate durable ownership"); return
	var island=game.terrain_surface.archipelago
	var world=game.terrain_surface.continental_world
	var bridge=world.column_recovery
	if bridge==null or bridge.active or not is_instance_valid(island.recovery_barrier):
		_fail("Column startup released original barriers prematurely"); return
	if not await _wait(func()->bool: return bridge.active):
		_fail("Column barrier synchronization failed"); return
	if is_instance_valid(island.recovery_barrier) or not island.recovery_areas.is_empty() or island.owned_areas.size()!=owner.areas.size():
		_fail("Activation removed durable ownership or left stale area barriers"); return
	if not await _wait(func()->bool: return game.terrain_surface.initial_generation_complete() and not world.pending_teleport.is_finite()):
		_fail("Initial adventure arrival failed"); return
	if "cave" in OS.get_cmdline_user_args():
		if not await _exercise_cave_recovery(game,world,checkpoint):
			_fail("Live native cave recovery contract failed"); return
		print("LIVE DRY CAVE RECOVERY PASS ",owner.areas)
		game.queue_free()
		await process_frame
		quit(0)
		return
	if "acquire_second" in OS.get_cmdline_user_args():
		if not await _acquire_second(game,world,owner.areas):
			_fail("Actual second-owner acquisition failed"); return
		print("LIVE SECOND OWNER ACQUISITION PASS")
		quit(0)
		return
	if "multi_visit" in OS.get_cmdline_user_args():
		if owner.areas.size()!=2 or not await _visit_owners(game,world,checkpoint,owner.areas):
			_fail("Recovered two-owner travel failed"); return
		print("LIVE TWO OWNER VISIT PASS")
		game.queue_free()
		await process_frame
		quit(0)
		return
	if "seam_place" in OS.get_cmdline_user_args() or "seam_break" in OS.get_cmdline_user_args() or "seam_verify" in OS.get_cmdline_user_args():
		if owner.areas.size()!=2 or not await _exercise_seam_edit(game,world,checkpoint,owner.areas):
			_fail("Cross-owner construction transaction failed"); return
		var operation: String="place" if "seam_place" in OS.get_cmdline_user_args() else "break" if "seam_break" in OS.get_cmdline_user_args() else "verify"
		print("LIVE CROSS OWNER EDIT PASS ",operation," reverse=","reverse" in OS.get_cmdline_user_args())
		game.queue_free()
		await process_frame
		quit(0)
		return
	# Relocation is independent of walking across an ownership seam.
	# Codex's real acquired footprint has no eight-cell flat edge.
	# Preserve the original seam gate below; do not manufacture terrain.
	if "relocate_only" in OS.get_cmdline_user_args():
		var source:=_relocation_source(game,world,owner.areas)
		if not source.is_finite():
			_fail("No dry natural interior relocation source"); return
		print("REGIONAL RELOCATION SOURCE ",source," distant=","distant" in OS.get_cmdline_user_args())
		if not await _exercise_relocation(game,world,source):
			_fail("Interior guarded relocation failed: "+str(world.arrival_status())+" at "+str(world.hero_world_position())); return
		if not game._save():
			_fail("Relocation return checkpoint rejected"); return
		var saved:=PROGRESS.load_progress(PATH,false)
		var ledger=preload("res://scripts/world/island_ownership_ledger.gd")
		if ledger.digest(ledger.from_record(saved.get("island_ownership")))!=ledger.digest(ledger.from_record(checkpoint.get("island_ownership"))):
			_fail("Relocation changed durable ownership identity"); return
		var logical=preload("res://scripts/world/logical_world_coordinates.gd")
		if logical.decode_cell(saved.get("mainland_surface_cell"))!=[floori(source.x),floori(source.y),floori(source.z)]:
			_fail("Relocation saved wrong return cell"); return
		print("LIVE REGIONAL RELOCATION PASS distant=","distant" in OS.get_cmdline_user_args())
		game.queue_free()
		await process_frame
		quit(0)
		return
	if multi:
		if not await _exercise_multi_seam(game,world,checkpoint,owner.areas):
			_fail("Natural stepped multi-owner seam failed"); return
		print("LIVE COLUMN RECOVERY PASS ",owner.areas," ",bridge.adapter.stats())
		game.queue_free()
		await process_frame
		quit(0)
		return
	# Find a dry level seam on the real archipelago, never alter generator
	# heights to manufacture a passing traversal. Multi requires two owners.
	var seam:Vector2i=Vector2i.ZERO
	var direction:Vector2i=Vector2i.ZERO
	var height:int=0
	for area:Rect2i in owner.areas:
		if direction!=Vector2i.ZERO: break
		for edge:Vector2i in [Vector2i.LEFT,Vector2i.RIGHT,Vector2i.UP,Vector2i.DOWN]:
			var other:=Rect2i(area.position+edge*48,area.size)
			if multi!=(other in owner.areas): continue
			var tangent:=Vector2i(-edge.y,edge.x)
			for along:int in range(3,45):
				var inside:Vector2i
				if edge.x!=0:
					inside=Vector2i(area.position.x+(47 if edge.x>0 else 0),area.position.y+along)
				else:
					inside=Vector2i(area.position.x+along,area.position.y+(47 if edge.y>0 else 0))
				var h:int=island.terrain.height_at(inside.x,inside.y)
				if h<1: continue
				var level:=true
				for offset:int in range(-3,5):
					var p:=inside+edge*offset
					if island.terrain.height_at(p.x,p.y)!=h or island.terrain.caves.has_cave(p.x,p.y): level=false
				if not level: continue
				seam=inside
				direction=edge
				height=h
				break
			if direction!=Vector2i.ZERO: break
	if direction==Vector2i.ZERO:
		_fail("No natural level seam for this owner set; inspect fixture geography"); return
	var base:=Vector3(seam.x+0.5,height+0.05,seam.y+0.5)
	var normal:=Vector3(direction.x,0,direction.y)
	# Start outside the first region for single-owner recovery; for multi
	# either side is native. Use actual guarded teleport, not hero transform.
	var start:=base+normal*3.0
	var finish:=base-normal*2.0
	if not world.queue_teleport(start):
		_fail("Guarded seam approach refused"); return
	if not await _wait(func()->bool: return not world.pending_teleport.is_finite()):
		_fail("Seam approach timed out"); return
	if world.hero_world_position().distance_to(start)>1.0:
		_fail("Arrival recovered somewhere else instead of the requested floor"); return
	if not await _wait(func()->bool:
		return world._home_ready(start,finish)):
		_fail("Original population/native coverage did not admit seam"); return
	if not game.controls.move_to(world.scene_position(finish)):
		_fail("Actual RPG navigation refused native seam"); return
	if not await _wait(func()->bool:
		return world.hero_world_position().distance_to(finish)<0.75,30.0):
		_fail("Actor did not cross native seam"); return
	game.controls.cancel()
	var ray:=PhysicsRayQueryParameters3D.create(world.scene_position(finish+Vector3.UP*3),world.scene_position(finish-Vector3.UP*2),1,[game.hero.get_rid()])
	var hit:=root.world_3d.direct_space_state.intersect_ray(ray)
	if hit.is_empty() or not hit.collider.get_meta("voxel_tools_collision",false):
		_fail("Native floor missing after crossing"); return
	if world.stream.visible_sections.size()>world.stream.MAX_VISIBLE or not bridge._owner_current():
		_fail("Budget or owner identity changed"); return
	if not game.controls.move_to(world.scene_position(start)):
		_fail("Return navigation refused"); return
	if not await _wait(func()->bool: return world.hero_world_position().distance_to(start)<0.75,30.0):
		_fail("Return crossing failed"); return
	game.controls.cancel()
	if "relocate" in OS.get_cmdline_user_args():
		if not await _exercise_relocation(game,world,finish):
			_fail("Guarded relocation contract failed"); return
	if not game._save(false):
		_fail("Ordinary checkpoint rejected after live recovery"); return
	var saved:=PROGRESS.load_progress(PATH,false)
	if RES.decode(saved.get("island_ownership")).get("areas",[])!=owner.areas:
		_fail("Live gameplay save changed durable ownership"); return
	print("LIVE COLUMN RECOVERY PASS ",owner.areas," ",bridge.adapter.stats())
	game.queue_free()
	await process_frame
	quit(0)

# Natural surface candidates only. The original singleton flat-seam
# fixture remains unchanged. The two-owner seam may use legal one-cell
# steps; there is no edit to the generator, terrain or player transform.
func _seam_cell(island,p:Vector2i)->Vector3i:
	var h:int=island.terrain.height_at(p.x,p.y)
	if h<1 or island.terrain.caves.has_cave(p.x,p.y): return Vector3i(p.x,-99999,p.y)
	if not island.terrain.is_solid(p.x,h-1,p.y) or island.terrain.is_solid(p.x,h,p.y) or island.terrain.is_solid(p.x,h+1,p.y) or island.terrain.is_solid(p.x,h+2,p.y): return Vector3i(p.x,-99999,p.y)
	return Vector3i(p.x,h,p.y)

func _seam_route(game,world,areas:Array)->Array[Vector3i]:
	var island=world.terrain.archipelago
	var candidates:=0
	var best:Array[Vector3i]=[]
	var best_score:=INF
	for area:Rect2i in areas:
		for edge:Vector2i in [Vector2i.LEFT,Vector2i.RIGHT,Vector2i.UP,Vector2i.DOWN]:
			var other:=Rect2i(area.position+edge*48,area.size)
			if other not in areas: continue
			var tangent:=Vector2i(-edge.y,edge.x)
			var border:=area.position
			if edge.x>0: border.x+=47
			if edge.y>0: border.y+=47
			if tangent.x<0: border.x+=47
			if tangent.y<0: border.y+=47
			# Use a narrow band of actual terrain around the shared edge.
			# All routes start two cells inside one region and end at
			# least two cells inside the other. BFS permits a short bend.
			var cells:Dictionary={}
			for along:int in range(3,45):
				for offset:int in range(-3,5):
					var at:=border+tangent*along+edge*offset
					var p:=_seam_cell(island,at)
					if p.y==-99999: continue
					if not game.prop_placement.available(Vector3(p)+Vector3(0.5,0.05,0.5),0.4): continue
					cells[Vector2i(offset,along)]=p
			for along:int in range(3,45):
				var start:=Vector2i(3,along)
				if not cells.has(start): continue
				var queue:Array[Vector2i]=[start]
				var parent:Dictionary={start:start}
				var distance:Dictionary={start:0}
				var cursor:=0
				while cursor<queue.size():
					var key:Vector2i=queue[cursor]
					cursor+=1
					if key.x==-2:
						var route:Array[Vector3i]=[]
						var back:=key
						while back!=start:
							route.push_front(cells[back])
							back=parent[back]
						route.push_front(cells[start])
						var steps:=0
						for i:int in range(1,route.size()): steps+=absi(route[i].y-route[i-1].y)
						var score:float=route.size()+steps*0.5
						candidates+=1
						if score<best_score:
							best_score=score
							best=route
						break
					if int(distance[key])>=10: continue
					var from:Vector3i=cells[key]
					for direction:Vector2i in [Vector2i.LEFT,Vector2i.UP,Vector2i.DOWN,Vector2i.RIGHT]:
						var next:=key+direction
						if parent.has(next) or not cells.has(next): continue
						var dest:Vector3i=cells[next]
						if absf(float(dest.y-from.y))>minf(1.0,game.hero.max_auto_step_height): continue
						var high:=maxi(from.y,dest.y)
						var clear:=true
						for p:Vector3i in [from,dest]:
							for y:int in range(p.y,high+2):
								if island.terrain.is_solid(p.x,y,p.z): clear=false
						if not clear: continue
						parent[next]=key
						distance[next]=int(distance[key])+1
						queue.append(next)
	print("MULTI SEAM candidates=",candidates," selected=",best," score=",best_score)
	return best

func _seam_walk(game,world,target:Vector3,label:String)->bool:
	# Actual click-navigation remains authoritative. Allow the normal
	# stream to synchronize the nearby corridor before issuing a click.
	var at:Vector3=world.hero_world_position()
	if not await _wait(func()->bool: return world._home_ready(at,target),30.0):
		return _relocation_failed(world,label+" corridor not admitted")
	var planner=preload("res://scripts/navigation/crafting_station_path.gd")
	if not planner.uses_native_route(game,world.scene_position(at),world.scene_position(target)):
		return _relocation_failed(world,label+" recovered surface owners did not select native navigation")
	if not game.controls.move_to(world.scene_position(target)):
		var from_cell:=Vector3i(floori(at.x),floori(at.y+0.15),floori(at.z))
		var to_cell:=Vector3i(floori(target.x),floori(target.y+0.15),floori(target.z))
		print("MULTI SEAM native plan refused start=",from_cell," ready=",world.native_navigation_cell_ready(from_cell)," goal=",to_cell," ready=",world.native_navigation_cell_ready(to_cell))
		return _relocation_failed(world,label+" navigation refused")
	if not game.hero.native_path_navigation:
		return _relocation_failed(world,label+" planner did not install native waypoints")
	var deadline:=Time.get_ticks_msec()+30000
	while Time.get_ticks_msec()<deadline:
		await physics_frame
		if world.pending_teleport.is_finite() or not world.column_recovery._owner_current() or world.stream.visible_sections.size()>world.stream.MAX_VISIBLE: return _relocation_failed(world,label+" ownership/budget changed")
		# Let the actual native waypoint solver finish. A 0.65-block
		# distance alone admits the neighbouring cell and an early cancel
		# would make the exact saved-cell assertion impossible.
		var arrived:Vector3=world.hero_world_position()
		var expected_cell:=Vector3i(floori(target.x),floori(target.y+0.15),floori(target.z))
		var actual_cell:=Vector3i(floori(arrived.x),floori(arrived.y+0.15),floori(arrived.z))
		if not game.controls.navigating and not game.hero.interaction_moving:
			if actual_cell!=expected_cell or arrived.distance_to(target)>0.30:
				return _relocation_failed(world,label+" route stopped outside exact destination cell")
			return await _await_native_floor(game,world,target,0.30,label)
	print("MULTI SEAM WALK stopped ",label," at=",world.hero_world_position()," target=",target," navigating=",game.controls.navigating)
	return false

func _exercise_multi_seam(game,world,checkpoint:Dictionary,areas:Array)->bool:
	var route:=_seam_route(game,world,areas)
	if route.is_empty(): return false
	var start:=Vector3(route.front())+Vector3(0.5,0.05,0.5)
	var finish:=Vector3(route.back())+Vector3(0.5,0.05,0.5)
	var ledger=preload("res://scripts/world/island_ownership_ledger.gd")
	var digest:String=ledger.digest(ledger.from_record(checkpoint.get("island_ownership")))
	if not world.queue_teleport(start): return _relocation_failed(world,"seam start refused")
	if not await _wait(func()->bool: return not world.pending_teleport.is_finite(),90.0): return false
	if not await _await_native_floor(game,world,start,0.75,"seam start"): return false
	if not await _seam_walk(game,world,finish,"seam crossing"): return false
	if not await _seam_walk(game,world,start,"seam return"): return false
	if not game._save(): return _relocation_failed(world,"seam return save rejected")
	var saved:=PROGRESS.load_progress(PATH,false)
	if ledger.digest(ledger.from_record(saved.get("island_ownership")))!=digest: return false
	var logical=preload("res://scripts/world/logical_world_coordinates.gd")
	var expected:Array=[floori(start.x),floori(start.y),floori(start.z)]
	if logical.decode_cell(saved.get("mainland_surface_cell"))!=expected or logical.decode_position(saved.get("mainland_logical_position")).get("cell")!=expected:
		print("MULTI SEAM CHECKPOINT expected=",expected," surface=",saved.get("mainland_surface_cell")," logical=",saved.get("mainland_logical_position")," actual=",world.hero_world_position())
		return _relocation_failed(world,"seam return saved wrong cell")
	print("LIVE NATURAL STEPPED SEAM PASS ",start," -> ",finish," -> ",start)
	return true

# Cross-owner edits use the real existing transaction, not direct
# voxel writes or a synthetic save. This lane is independent of the
# walking fixture and does not claim desktop/touch pointer acceptance.
func _seam_material_total(game)->int:
	var total:=int(game.inventory.get("stone",0))
	for row in game.building.drops.stacks:
		if row.item=="stone": total+=int(row.amount)
	return total

func _seam_owner_at(areas:Array,cell:Vector3i)->int:
	for i:int in range(areas.size()):
		if areas[i].has_point(Vector2i(cell.x,cell.z)): return i
	return -1

func _seam_edit_ray(world,game,cell:Vector3i,height:float)->bool:
	var at:=Vector3(cell)+Vector3(0.5,0,0.5)
	var ray:=PhysicsRayQueryParameters3D.create(world.scene_position(at+Vector3.UP*2.0),world.scene_position(at-Vector3.UP),1,[game.hero.get_rid()])
	var hit:=root.world_3d.direct_space_state.intersect_ray(ray)
	return not hit.is_empty() and is_instance_valid(hit.collider) and hit.collider.get_meta("voxel_tools_collision",false) and hit.collider.get_meta("physical_voxel_section",false) and absf(world.world_position(hit.position).y-height)<0.02 and Vector3(hit.normal).y>0.7

func _seam_edit_ready(game,world,cell:Vector3i)->bool:
	return world.column_recovery.edit_coverage_current(cell) and game.building._island_edit_blocker(cell)==&"" and world.stream.staged_edit.is_empty() and game.building.pending_terrain.is_empty()

func _seam_edit_failure(game,world,cell:Vector3i,reason:String)->bool:
	print("CROSS OWNER EDIT FAILED ",reason," cell=",cell," blocker=",game.building._island_edit_blocker(cell)," actor=",world.hero_world_position()," pending=",game.building.pending_terrain.keys()," staged=",world.stream.staged_edit.keys()," visible=",world.stream.visible_sections.size()," inventory=",game.inventory.get("stone")," total=",_seam_material_total(game)," wear=",game.construction_tool_remaining("pickaxe"))
	return false

func _exercise_seam_edit(game,world,checkpoint:Dictionary,areas:Array)->bool:
	var ledger=preload("res://scripts/world/island_ownership_ledger.gd")
	var logical=preload("res://scripts/world/logical_world_coordinates.gd")
	var digest:String=ledger.digest(ledger.from_record(checkpoint.get("island_ownership")))
	var reverse:bool="reverse" in OS.get_cmdline_user_args()
	var placing:bool="seam_place" in OS.get_cmdline_user_args()
	var verifying:bool="seam_verify" in OS.get_cmdline_user_args()
	var oracle_path: String="user://cross-owner-edit-"+("reverse" if reverse else "forward")+".json"
	var cell:=Vector3i.ZERO
	var foot:=Vector3i.ZERO
	var oracle:Dictionary={}
	var stone:int=game.building.DROPS.MATERIALS["stone"]
	game.building.selected_item="stone"
	var store=world.stream.streamer.world.voxels
	if placing:
		var route:=_seam_route(game,world,areas)
		if route.is_empty(): return false
		if reverse: route.reverse()
		foot=route.front()
		var from_owner:=_seam_owner_at(areas,foot)
		for candidate:Vector3i in route:
			if _seam_owner_at(areas,candidate)==from_owner: continue
			cell=candidate
			break
		if cell==Vector3i.ZERO or from_owner<0: return false
		var at:=Vector3(foot)+Vector3(0.5,0.05,0.5)
		if not world.queue_teleport(at): return false
		if not await _wait(func()->bool: return not world.pending_teleport.is_finite(),90.0): return false
		if not await _await_native_floor(game,world,at,0.30,"cross-owner edit source"): return false
		# Only test inventory/tool provisioning. Terrain and ownership
		# are exclusively the real previously acquired checkpoint.
		game.inventory.stone=3
		game.inventory.pickaxe=1
		game.equipment.tool_mining="pickaxe"
		game.construction_tool_condition["pickaxe"]=3
		if not await _wait(func()->bool: return _seam_edit_ready(game,world,cell),20.0):
			return _seam_edit_failure(game,world,cell,"placement halo not admitted")
		if store.voxel_at(cell)!=0 or not game.building.can_place(cell) or not _seam_edit_ray(world,game,cell,float(cell.y)):
			return _seam_edit_failure(game,world,cell,"placement preflight")
		if not game._save(): return false
		oracle={"cell":logical.encode_cell([cell.x,cell.y,cell.z]),"foot":logical.encode_cell([foot.x,foot.y,foot.z]),"ledger":digest,"total":_seam_material_total(game),"inventory":int(game.inventory.stone),"condition":game.construction_tool_remaining("pickaxe")}
		var file:=FileAccess.open(oracle_path,FileAccess.WRITE)
		if file==null: return false
		file.store_string(JSON.stringify(oracle))
		file.close()
	else:
		var raw:Variant=JSON.parse_string(FileAccess.get_file_as_string(oracle_path))
		if not raw is Dictionary or raw.get("ledger")!=digest: return false
		oracle=raw
		var a:Array=logical.decode_cell(oracle.get("cell"))
		var b:Array=logical.decode_cell(oracle.get("foot"))
		if a.size()!=3 or b.size()!=3: return false
		cell=Vector3i(a[0],a[1],a[2])
		foot=Vector3i(b[0],b[1],b[2])
		if logical.decode_cell(checkpoint.get("mainland_surface_cell"))!=b: return _seam_edit_failure(game,world,cell,"fresh process wrong saved foot cell")
		if not await _await_native_floor(game,world,Vector3(foot)+Vector3(0.5,0.05,0.5),0.30,"cross-owner edit restart"): return false
		if not await _wait(func()->bool: return _seam_edit_ready(game,world,cell),20.0): return _seam_edit_failure(game,world,cell,"restart halo not admitted")
		var expected_id:int=0 if verifying else stone
		var expected_total:int=int(oracle.total) if verifying else int(oracle.total)-1
		var expected_wear:int=int(oracle.condition)-(1 if verifying else 0)
		if store.voxel_at(cell)!=expected_id or _seam_material_total(game)!=expected_total or game.construction_tool_remaining("pickaxe")!=expected_wear or not _seam_edit_ray(world,game,cell,float(cell.y)+(0.0 if verifying else 1.0)):
			return _seam_edit_failure(game,world,cell,"fresh process voxel/collider/accounting mismatch")
		if verifying:
			print("CROSS OWNER EDIT durable break verified cell=",cell," owner=",_seam_owner_at(areas,cell)," total=",expected_total," wear=",expected_wear)
			return true
	var source_owner:=_seam_owner_at(areas,foot)
	var target_owner:=_seam_owner_at(areas,cell)
	if source_owner<0 or target_owner<0 or source_owner==target_owner: return false
	# The target is the first cell on the opposite side: its six-face
	# edit halo must include the neighbour in the departure owner.
	var shared:=false
	for offset:Vector3i in [Vector3i.LEFT,Vector3i.RIGHT,Vector3i.FORWARD,Vector3i.BACK]:
		if _seam_owner_at(areas,cell+offset)==source_owner: shared=true
	if not shared: return false
	var material:int=stone if placing else 0
	var tool: String="" if placing else "pickaxe"
	if not game.building._request_terrain(cell,material,"stone",false,tool):
		return _seam_edit_failure(game,world,cell,"real edit request refused")
	if not await _wait(func()->bool: return game.building.pending_terrain.is_empty() and world.stream.staged_edit.is_empty(),30.0):
		return _seam_edit_failure(game,world,cell,"publication did not finish")
	var expected_total:int=int(oracle.total)-(1 if placing else 0)
	var expected_wear:int=int(oracle.condition)-(0 if placing else 1)
	if store.voxel_at(cell)!=material or _seam_material_total(game)!=expected_total or game.construction_tool_remaining("pickaxe")!=expected_wear:
		return _seam_edit_failure(game,world,cell,"committed voxel/accounting mismatch")
	if placing and int(game.inventory.stone)!=int(oracle.inventory)-1: return _seam_edit_failure(game,world,cell,"placement debit mismatch")
	if not await _wait(func()->bool: return _seam_edit_ray(world,game,cell,float(cell.y)+(1.0 if placing else 0.0)),10.0):
		return _seam_edit_failure(game,world,cell,"published native collider mismatch")
	var saved:=PROGRESS.load_progress(PATH,false)
	if ledger.digest(ledger.from_record(saved.get("island_ownership")))!=digest or world.stream.visible_sections.size()>world.stream.MAX_VISIBLE:
		return _seam_edit_failure(game,world,cell,"owner or residency changed")
	# Do not save again here. The next process must recover the
	# original production edit checkpoint, not a fixture repair save.
	print("CROSS OWNER EDIT committed cell=",cell," from=",source_owner," to=",target_owner," total=",expected_total," wear=",expected_wear)
	return true

# Real production acquisition, using the same stage/publish functions
# consumed by the GM command at a physics boundary. No synthetic ledger.
func _all_columns_closed(world)->bool:
	if world.column_recovery==null or not world.column_recovery.active or not world.stream.recovery_pins.is_empty(): return false
	var adapter=world.column_recovery.adapter
	for col:Vector2i in adapter.model.columns:
		if adapter.model.state(col)!=adapter.RESIDENCY.CLOSED: return false
	return true

# Sample all sides, not merely the outward normal from the first
# owner. Check that every nonempty legacy chunk fits the ordinary
# streaming radius. Prioritize sites further from the closed owner.
# Runtime floor/coverage/actor checks remain authoritative.
func _second_owner_approaches(game,world,first:Rect2i,area:Rect2i)->Array[Vector3]:
	var island=world.terrain.archipelago
	var chunks:Array[Vector2i]=[]
	for z:int in range(area.position.y,area.end.y,12):
		for x:int in range(area.position.x,area.end.x,12):
			var chunk:=Vector2i(x,z)
			if not island._empty_handoff_chunk(chunk): chunks.append(chunk)
	var rows:Array[Dictionary]=[]
	var seen:Dictionary={}
	var dry:=0
	var covered:=0
	var radius:int=island._active_radius()*12
	var centre:=area.position+Vector2i(24,24)
	for side:Vector2i in [Vector2i.LEFT,Vector2i.UP,Vector2i.DOWN,Vector2i.RIGHT]:
		var tangent:=Vector2i(-side.y,side.x)
		for distance:int in range(29,43,2):
			for along:int in range(-22,23,2):
				var cell:=centre+side*distance+tangent*along
				if seen.has(cell) or area.grow(3).has_point(cell) or first.grow(3).has_point(cell): continue
				seen[cell]=true
				var h:int=island.terrain.height_at(cell.x,cell.y)
				if h<1 or island.terrain.caves.has_cave(cell.x,cell.y): continue
				if not island.terrain.is_solid(cell.x,h-1,cell.y) or island.terrain.is_solid(cell.x,h,cell.y) or island.terrain.is_solid(cell.x,h+1,cell.y) or island.terrain.is_solid(cell.x,h+2,cell.y): continue
				dry+=1
				var at:=Vector3(cell.x+0.5,h+0.05,cell.y+0.5)
				var stream_centre:Vector2i=island._cell_at(at)
				var fits:=true
				for chunk:Vector2i in chunks:
					var d:Vector2i=chunk-stream_centre
					if absi(d.x)>radius or absi(d.y)>radius: fits=false; break
				if not fits: continue
				covered+=1
				if not game.prop_placement.available(at,0.4): continue
				var delta:=cell.clamp(first.position,first.end-Vector2i.ONE)-cell
				rows.append({"at":at,"distance":delta.length_squared(),"chunk":stream_centre})
	rows.sort_custom(func(a:Dictionary,b:Dictionary)->bool: return a.distance>b.distance)
	var selected:Array[Vector3]=[]
	var selected_chunks:Dictionary={}
	# Avoid retrying almost identical approaches. Keep at most six
	# distinct streaming windows per candidate and a finite CI budget.
	for row:Dictionary in rows:
		if selected_chunks.has(row.chunk): continue
		selected_chunks[row.chunk]=true
		selected.append(row.at)
		if selected.size()>=6: break
	print("SECOND OWNER geography area=",area," dry=",dry," covered=",covered," props_clear=",rows.size()," windows=",selected.size()," nonempty_chunks=",chunks.size())
	return selected

func _acquire_second(game,world,areas:Array)->bool:
	if areas.size()!=1 or OS.get_environment("OUTPOST_MULTI_OWNER_ACQUIRE")!="1": return false
	var island=world.terrain.archipelago
	var first:Rect2i=areas[0]
	var ledger=preload("res://scripts/world/island_ownership_ledger.gd")
	var previous:Dictionary=ledger.from_record(game.island_recovery_record)
	var before_files:PackedStringArray=PROGRESS.extension_files(PATH)
	for edge:Vector2i in [Vector2i.LEFT,Vector2i.DOWN,Vector2i.UP,Vector2i.RIGHT]:
		var area:=Rect2i(first.position+edge*48,first.size)
		if area.position.x< -384 or area.position.y< -384 or area.end.x>384 or area.end.y>384: continue
		if area.intersects(Rect2i(-96,-96,192,192)): continue
		var cave_free:=true
		for cell:Vector2i in island.terrain.caves.floors:
			if area.grow(3).has_point(cell): cave_free=false; break
		if not cave_free: continue
		var dry:=0
		for x:int in range(area.position.x+2,area.end.x-2,4):
			for z:int in range(area.position.y+2,area.end.y-2,4):
				if island.terrain.height_at(x,z)>1: dry+=1
		if dry==0: continue
		var approaches:=_second_owner_approaches(game,world,first,area)
		print("SECOND OWNER candidate=",area," dry_samples=",dry," approaches=",approaches)
		var prepared:=false
		for approach:Vector3 in approaches:
			if not world.queue_teleport(approach):
				print("SECOND OWNER approach refused ",approach)
				continue
			if not await _wait(func()->bool: return not world.pending_teleport.is_finite(),90.0): return false
			if world.hero_world_position().distance_to(approach)>0.75:
				print("SECOND OWNER approach not reached ",approach," at=",world.hero_world_position())
				continue
			if not await _wait(func()->bool:
				return game.hero.is_on_floor() and not game.hero.swimming and _all_columns_closed(world) and world.island_handoff_actor_safe(first) and world.island_handoff_actor_safe(area) and not island.section_handoff_coverage(area,world.stream).is_empty(),20.0):
				print("SECOND OWNER preflight refused ",area," approach=",approach," closed=",_all_columns_closed(world)," first_safe=",world.island_handoff_actor_safe(first)," actor_safe=",world.island_handoff_actor_safe(area)," grounded=",game.hero.is_on_floor()," coverage=",island.section_handoff_coverage(area,world.stream).keys())
				continue
			if not world.stage_additional_owner(area):
				print("SECOND OWNER stage refused ",area," visible=",world.stream.visible_sections.size())
				continue
			if not await _wait(func()->bool: return world.island_handoff_ready_to_commit(),60.0):
				print("SECOND OWNER preparation failed ",area," prepared=",world.stream.owner_handoff.get("prepared",{}).size())
				world.cancel_island_handoff()
				continue
			prepared=true
			break
		if not prepared: continue
		# The commit may deliberately freeze gameplay and return to title.
		# Read the durable result before any subsequent frame.
		if not world.publish_additional_owner(): return false
		if not world.extension_restart_required: return false
		var saved:=PROGRESS.load_progress(PATH,false)
		var next:Dictionary=ledger.from_record(saved.get("island_ownership"))
		var decoded:=RES.decode(saved.get("island_ownership"))
		if not decoded.ok or decoded.areas.size()!=2 or first not in decoded.areas or area not in decoded.areas or not ledger.transition_valid(previous,next): return false
		if PROGRESS.extension_files(PATH).size()!=before_files.size()+2: return false
		print("SECOND OWNER durable areas=",decoded.areas," ledger=",ledger.digest(next))
		return true
	print("SECOND OWNER no admissible adjacent legacy footprint")
	return false

func _visit_owners(game,world,checkpoint:Dictionary,areas:Array)->bool:
	var ledger=preload("res://scripts/world/island_ownership_ledger.gd")
	var digest:String=ledger.digest(ledger.from_record(checkpoint.get("island_ownership")))
	# Recovered owners must independently admit real native collision.
	# This is not a claim of continuous seam walking or cross-seam edits.
	for area:Rect2i in [areas[0],areas[1],areas[0]]:
		var at:=_relocation_source(game,world,[area])
		if not at.is_finite() or not world.queue_teleport(at): return false
		if not await _wait(func()->bool: return not world.pending_teleport.is_finite(),90.0): return false
		if not await _await_native_floor(game,world,at,0.75,"owner "+str(area.position)): return false
		if not world.column_recovery._owner_current() or world.stream.visible_sections.size()>world.stream.MAX_VISIBLE: return false
		if not game._save(): return false
		var restored:=PROGRESS.load_progress(PATH,false)
		if ledger.digest(ledger.from_record(restored.get("island_ownership")))!=digest: return false
	return true

# A teleport uses a centered capsule and a real synchronized native ray,
# not a flat 3x3 platform. Prefer the previously exercised west-edge
# route, then scan other interior cells. No modification to the generator.
func _relocation_source(game,world,areas:Array)->Vector3:
	var island=world.terrain.archipelago
	var dry_count:=0
	var clear_count:=0
	var available_count:=0
	for area:Rect2i in areas:
		# x=+2 is on the historical exchange crossing, while still
		# leaving a full cell between the capsule and ownership edge.
		for x:int in range(area.position.x+2,area.end.x-2):
			for z:int in range(area.position.y+2,area.end.y-2):
				var h:int=island.terrain.height_at(x,z)
				if h<1 or h>100: continue
				dry_count+=1
				if island.terrain.caves.has_cave(x,z): continue
				if not island.terrain.is_solid(x,h-1,z) or island.terrain.is_solid(x,h,z) or island.terrain.is_solid(x,h+1,z) or island.terrain.is_solid(x,h+2,z): continue
				clear_count+=1
				var at:=Vector3(x+0.5,h+0.05,z+0.5)
				if not game.prop_placement.available(at,0.4): continue
				available_count+=1
				# Prefer a flat cardinal neighbour for ordinary movement
				# at the landing, but the actual capsule fit, collision
				# and return are still checked by the production code.
				for dir:Vector2i in [Vector2i.RIGHT,Vector2i.UP,Vector2i.DOWN,Vector2i.LEFT]:
					var neighbour:=Vector2i(x,z)+dir
					if not area.has_point(neighbour): continue
					if island.terrain.height_at(neighbour.x,neighbour.y)!=h or island.terrain.caves.has_cave(neighbour.x,neighbour.y): continue
					print("REGIONAL SOURCE candidate=",at," neighbour=",neighbour," dry=",dry_count," clear=",clear_count," available=",available_count)
					return at
	print("REGIONAL SOURCE rejected geography dry=",dry_count," clear=",clear_count," available=",available_count," areas=",areas)
	return Vector3.INF

func _relocation_failed(world,reason:String)->bool:
	print("REGIONAL RELOCATION FAILED ",reason," at=",world.hero_world_position()," pending=",world.pending_teleport," origin=",world.current_origin()," status=",world.arrival_status()," visible=",world.stream.visible_sections.size()," actor_pins=",world.stream.actor_sections.size()," relocation=",world.relocation.keys())
	return false

# A published arrival is not necessarily a grounded CharacterBody yet.
# Observe the actual physics step, not an arbitrary two-frame delay.
func _floor_receipt(game,world,expected:Vector3,tolerance:float)->Dictionary:
	var at:Vector3=world.hero_world_position()
	var ray:=PhysicsRayQueryParameters3D.create(world.scene_position(at+Vector3.UP*0.6),world.scene_position(at-Vector3.UP*0.6),game.hero.collision_mask,[game.hero.get_rid()])
	var hit:=root.world_3d.direct_space_state.intersect_ray(ray)
	var native:bool=not hit.is_empty() and is_instance_valid(hit.collider) and hit.collider.get_meta("voxel_tools_collision",false) and hit.collider.get_meta("physical_voxel_section",false)
	var height_error:float=absf(world.world_position(hit.position).y-at.y) if not hit.is_empty() else INF
	var receipt:Dictionary={"at":at,"expected":expected,"grounded":game.hero.is_on_floor(),"swimming":game.hero.swimming,"velocity":game.hero.velocity,"native":native,"collider":str(hit.get("collider")),"normal":hit.get("normal",Vector3.ZERO),"floor_error":height_error}
	receipt["ready"]=not world.pending_teleport.is_finite() and world.relocation.is_empty() and at.distance_to(expected)<tolerance and receipt.grounded and not receipt.swimming and native and height_error<0.18 and Vector3(receipt.normal).y>=0.7 and world._home_ready(at,at)
	return receipt

func _await_native_floor(game,world,expected:Vector3,tolerance:float,label:String)->bool:
	var deadline:=Time.get_ticks_msec()+10000
	var receipt:Dictionary={}
	var consecutive:=0
	while Time.get_ticks_msec()<deadline:
		await physics_frame
		receipt=_floor_receipt(game,world,expected,tolerance)
		if receipt.ready:
			consecutive+=1
			if consecutive>=2:
				print("REGIONAL FLOOR ",label," ",receipt)
				return true
		else: consecutive=0
	print("REGIONAL FLOOR NOT SETTLED ",label," ",receipt)
	return false

# Search signed regions, not a single arbitrary patch of ocean. Keep a
# bounded deterministic probe budget and choose the candidate before
# queueing travel. No terrain generation override or landing fallback.
func _distant_destination(world,source:Vector3,pins:Dictionary)->Vector3:
	var policy=preload("res://scripts/world/regional_relocation_policy.gd")
	var tested:=0
	var dry:=0
	var compatible:=0
	# Samples sit at the interior of a native section and far enough
	# away to require staging even if the exact home origin changes.
	for radius:int in range(12288,world.half_extent-512,4096):
		for along:int in range(-radius,radius+1,1024):
			for point:Vector2i in [Vector2i(radius,along),Vector2i(-radius,along),Vector2i(along,radius),Vector2i(along,-radius)]:
				var x:int=point.x+8
				var z:int=point.y+8
				if not world.contains(x,z): continue
				tested+=1
				var h:float=world.surface_y_at(x+0.5,z+0.5)
				if h<=1.0 or h>=100.0: continue
				dry+=1
				var at:=Vector3(x+0.5,h+0.05,z+0.5)
				if policy.classify(source,world._target_origin(at),pins,true)!=policy.STAGE_HOME: continue
				compatible+=1
				# A level cardinal neighbour is a geography filter,
				# not proof of collision. Runtime arrival still must
				# pass the real capsule and grounded native receipts.
				if absf(world.surface_y_at(x+1.5,z+0.5)-h)>=0.01: continue
				var column:Dictionary=world.source.column(x,z)
				if world.source.tree_at(x,z,column)>0 or world.source.camp_overlaps(x,z,3): continue
				print("REGIONAL DISTANT candidate=",at," biome=",column.get("biome")," origin=",world._target_origin(at)," tested=",tested," dry=",dry," staged=",compatible)
				return at
	print("REGIONAL DISTANT rejected geography tested=",tested," dry=",dry," staged=",compatible," extent=",world.half_extent)
	return Vector3.INF

func _exercise_relocation(game,world,owned:Vector3)->bool:
	if not world.floating_origin_preview or not world.queue_teleport(owned): return _relocation_failed(world,"if not world.floating_origin_preview or not world.queue_teleport(owned)")
	if not await _wait(func()->bool: return not world.pending_teleport.is_finite()): return _relocation_failed(world,"if not await _wait(func()->bool: return not world.pending_teleport.is_finite())")
	if world.hero_world_position().distance_to(owned)>0.75: return _relocation_failed(world,"if world.hero_world_position().distance_to(owned)>0.75")
	if not await _await_native_floor(game,world,owned,0.75,"source"): return _relocation_failed(world,"source capsule did not settle on native floor")
	var source:Vector3=world.hero_world_position()
	print("REGIONAL RELOCATION native source admitted ",source)
	var pins:Dictionary=world._collect(source,source)
	if pins.is_empty(): return _relocation_failed(world,"if pins.is_empty()")
	# A deliberately invalid vertical owned destination must not remove
	# the occupied floor or advance the shared save. Force elapsed time
	# only after observing the pending source reservation.
	if not world.queue_teleport(Vector3(source.x,100.0,source.z)): return _relocation_failed(world,"if not world.queue_teleport(Vector3(source.x,100.0,source.z))")
	if game._save(false): return _relocation_failed(world,"if game._save(false)")
	for key:String in pins:
		if not world.stream.actor_sections.has(key): return _relocation_failed(world,"if not world.stream.actor_sections.has(key)")
		if world.stream.hide_section(pins[key]): return _relocation_failed(world,"if world.stream.hide_section(pins[key])")
	world.resume_seconds=world.ARRIVAL_TIMEOUT+1.0
	if not await _wait(func()->bool: return not world.pending_teleport.is_finite(),30.0): return _relocation_failed(world,"if not await _wait(func()->bool: return not world.pending_teleport.is_finite(),30.0)")
	if world.hero_world_position().distance_to(source)>0.1 or not world.relocation.is_empty(): return _relocation_failed(world,"if world.hero_world_position().distance_to(source)>0.1 or not world.relocation.is_empty()")
	for section:Vector3i in pins.values():
		if not world.stream.is_physics_ready(section): return _relocation_failed(world,"if not world.stream.is_physics_ready(section)")
		if not world.stream.actor_sections.has(world._key(section)): return _relocation_failed(world,"if not world.stream.actor_sections.has(world._key(section))")
	var rollback_ray:=PhysicsRayQueryParameters3D.create(world.scene_position(source+Vector3.UP*2),world.scene_position(source-Vector3.UP*2),1,[game.hero.get_rid()])
	var rollback_hit:=root.world_3d.direct_space_state.intersect_ray(rollback_ray)
	if rollback_hit.is_empty() or not rollback_hit.collider.get_meta("voxel_tools_collision",false): return _relocation_failed(world,"if rollback_hit.is_empty() or not rollback_hit.collider.get_meta(\"voxel_tools_collision\",false)")
	if world.player_sections!=world._collect(source,source): return _relocation_failed(world,"if world.player_sections!=world._collect(source,source)")
	if not await _await_native_floor(game,world,source,0.1,"retained rollback"): return _relocation_failed(world,"rollback source floor did not settle")
	print("REGIONAL RELOCATION retained-source rollback passed")
	# Use original mountain gateway from the verified seed's GM route;
	# its origin differs but both windows fit the same precision envelope.
	var target:=Vector3(728.5,42.45,720.5)
	if "distant" in OS.get_cmdline_user_args():
		target=_distant_destination(world,source,pins)
		if not target.is_finite(): return _relocation_failed(world,"no qualifying distant natural mainland landing")
	if not world.queue_teleport(target): return _relocation_failed(world,"if not world.queue_teleport(target)")
	var staged:bool=world.relocation.staging
	if staged!=("distant" in OS.get_cmdline_user_args()): return _relocation_failed(world,"if staged!=(\"distant\" in OS.get_cmdline_user_args())")
	var deadline:=Time.get_ticks_msec()+180000
	var saw_stage:=false
	while world.pending_teleport.is_finite() and Time.get_ticks_msec()<deadline:
		if world.stream.visible_sections.size()>world.stream.MAX_VISIBLE: return _relocation_failed(world,"if world.stream.visible_sections.size()>world.stream.MAX_VISIBLE")
		if world.hero_world_position().distance_to(source)<0.1:
			for key:String in pins:
				if not world.stream.visible_sections.has(key) or not world.stream.actor_sections.has(key): return _relocation_failed(world,"if not world.stream.visible_sections.has(key) or not world.stream.actor_sections.has(key)")
		if staged and not world.relocation.get("staging",true):
			saw_stage=true
		await physics_frame
	if world.pending_teleport.is_finite() or world.hero_world_position().distance_to(target)>1.0: return _relocation_failed(world,"if world.pending_teleport.is_finite() or world.hero_world_position().distance_to(target)>1.0")
	if staged and not saw_stage: return _relocation_failed(world,"if staged and not saw_stage")
	if world.current_origin()==[0,0,0]: return _relocation_failed(world,"if world.current_origin()==[0,0,0]")
	var landed:Vector3=world.hero_world_position()
	var actual:Dictionary=world._collect(landed,landed)
	for key:String in actual:
		if not world.stream.actor_sections.has(key) or not world.stream.is_physics_ready(actual[key]): return _relocation_failed(world,"if not world.stream.actor_sections.has(key) or not world.stream.is_physics_ready(actual[key])")
	if not await _await_native_floor(game,world,target,1.0,"destination"): return _relocation_failed(world,"destination capsule did not settle on native floor")
	print("REGIONAL RELOCATION target admitted ",landed," origin=",world.current_origin())
	if "distant" in OS.get_cmdline_user_args():
		# Deliberately fail only after the incompatible mainland window
		# has actually been retired. Recovery must return to the exact
		# departure, not silently redirect to the original Outpost.
		var departure:Vector3=world.hero_world_position()
		var departure_origin:Array=world.current_origin().duplicate()
		var departure_pins:Dictionary=world._collect(departure,departure)
		if departure_pins.is_empty(): return _relocation_failed(world,"if departure_pins.is_empty()")
		var bad_target:=Vector3(-departure.x,120.0,-departure.z)
		if not world.queue_teleport(bad_target) or world.relocation.retain: return _relocation_failed(world,"if not world.queue_teleport(bad_target) or world.relocation.retain")
		if not await _wait(func()->bool: return world.relocation.get("source_detached",false),30.0): return _relocation_failed(world,"if not await _wait(func()->bool: return world.relocation.get(\"source_detached\",false),30.0)")
		if game._save(false) or world.hero_world_position().distance_to(departure)>0.1: return _relocation_failed(world,"if game._save(false) or world.hero_world_position().distance_to(departure)>0.1")
		if world.current_origin()==departure_origin: return _relocation_failed(world,"if world.current_origin()==departure_origin")
		world.resume_seconds=world.ARRIVAL_TIMEOUT+1.0
		if not await _wait(func()->bool: return not world.pending_teleport.is_finite(),45.0): return _relocation_failed(world,"if not await _wait(func()->bool: return not world.pending_teleport.is_finite(),45.0)")
		if world.current_origin()!=departure_origin or world.hero_world_position().distance_to(departure)>0.1: return _relocation_failed(world,"if world.current_origin()!=departure_origin or world.hero_world_position().distance_to(departure)>0.1")
		for key:String in departure_pins:
			if not world.stream.actor_sections.has(key) or not world.stream.is_physics_ready(departure_pins[key]): return _relocation_failed(world,"if not world.stream.actor_sections.has(key) or not world.stream.is_physics_ready(departure_pins[key])")
		var reconstructed:=PhysicsRayQueryParameters3D.create(world.scene_position(departure+Vector3.UP*2),world.scene_position(departure-Vector3.UP*2),1,[game.hero.get_rid()])
		if root.world_3d.direct_space_state.intersect_ray(reconstructed).is_empty(): return _relocation_failed(world,"if root.world_3d.direct_space_state.intersect_ray(reconstructed).is_empty()")
		if not await _await_native_floor(game,world,departure,0.1,"detached rollback"): return _relocation_failed(world,"reconstructed departure floor did not settle")
	print("REGIONAL RELOCATION returning to ",owned)
	if not world.queue_teleport(owned): return _relocation_failed(world,"if not world.queue_teleport(owned)")
	if not await _wait(func()->bool: return not world.pending_teleport.is_finite()): return _relocation_failed(world,"if not await _wait(func()->bool: return not world.pending_teleport.is_finite())")
	if world.hero_world_position().distance_to(owned)>0.75 or world.current_origin()!=[0,0,0]: return _relocation_failed(world,"if world.hero_world_position().distance_to(owned)>0.75 or world.current_origin()!=[0,0,0]")
	if not world.column_recovery._owner_current() or not world.relocation.is_empty(): return _relocation_failed(world,"if not world.column_recovery._owner_current() or not world.relocation.is_empty()")
	if not await _await_native_floor(game,world,owned,0.75,"return"): return _relocation_failed(world,"return capsule did not settle on native floor")
	print("GUARDED REGIONAL RELOCATION PASS staged=",staged)
	return true

## Prepared-slot lane: requires a real committed original cave receipt,
## not the synthetic disk policy fixture. Never manufacture geometry or
## position the hero directly. Actual process-kill acquisition still separate.
func _exercise_cave_recovery(game,world,checkpoint:Dictionary)->bool:
	var record:Dictionary=checkpoint.get("island_ownership",{})
	if not RES.has_cave_receipts(record): return false
	var island=world.terrain.archipelago
	var source=island.terrain
	if island.natural_population==null or source.caves.natural==null: return false
	var ledger=preload("res://scripts/world/island_ownership_ledger.gd")
	var digest:String=ledger.digest(ledger.from_record(record))
	var start:=Vector3i.ZERO
	var finish:=Vector3i.ZERO
	var found:=false
	for cell:Vector2i in source.caves.natural.ceilings:
		if not RES.cave_area_at(record,cell.x,cell.y): continue
		var floor_y:int=source.caves.floor_at(cell.x,cell.y)
		if floor_y<=0 or source.height_at(cell.x,cell.y)<floor_y+4: continue
		if not source.is_solid(cell.x,floor_y-1,cell.y) or source.is_solid(cell.x,floor_y,cell.y) or source.is_solid(cell.x,floor_y+1,cell.y) or source.is_solid(cell.x,floor_y+2,cell.y): continue
		for dir:Vector2i in [Vector2i.LEFT,Vector2i.RIGHT,Vector2i.UP,Vector2i.DOWN]:
			var other:=cell+dir
			if not RES.cave_area_at(record,other.x,other.y) or not source.caves.natural.ceilings.has(other): continue
			if (cell.x>>4)!=(other.x>>4) or (cell.y>>4)!=(other.y>>4): continue
			if source.caves.floor_at(other.x,other.y)!=floor_y or source.height_at(other.x,other.y)<floor_y+4: continue
			if not source.is_solid(other.x,floor_y-1,other.y) or source.is_solid(other.x,floor_y,other.y) or source.is_solid(other.x,floor_y+1,other.y) or source.is_solid(other.x,floor_y+2,other.y): continue
			start=Vector3i(cell.x,floor_y,cell.y)
			finish=Vector3i(other.x,floor_y,other.y)
			found=true
			break
		if found: break
	if not found:
		push_error("No qualifying natural two-cell dry cave lane in the committed footprint")
		return false
	var at:=Vector3(start)+Vector3(0.5,0.05,0.5)
	var goal:=Vector3(finish)+Vector3(0.5,0.05,0.5)
	if not world.queue_teleport(at): return false
	if not await _wait(func()->bool: return not world.pending_teleport.is_finite()): return false
	if world.hero_world_position().distance_to(at)>0.5: return false
	if not await _wait(func()->bool: return world.native_navigation_cell_ready(start) and world.native_navigation_edge_ready(start,finish),30.0): return false
	if not world.native_cave_owner_at(at) or not world.water_floor_classified(start) or world.flooded_at(at) or game.hero.swimming: return false
	var ray:=PhysicsRayQueryParameters3D.create(world.scene_position(at+Vector3.UP*0.6),world.scene_position(at-Vector3.UP*0.6),1,[game.hero.get_rid()])
	var hit:=root.world_3d.direct_space_state.intersect_ray(ray)
	if hit.is_empty() or not hit.collider.get_meta("voxel_tools_collision",false): return false
	if not game.controls.move_to(world.scene_position(goal)): return false
	if not await _wait(func()->bool: return world.hero_world_position().distance_to(goal)<0.4,30.0): return false
	game.controls.cancel()
	if not world.column_recovery._owner_current() or world.stream.visible_sections.size()>world.stream.MAX_VISIBLE: return false
	if not game._save(false): return false
	var restored:=PROGRESS.load_progress(PATH,false)
	return ledger.digest(ledger.from_record(restored.get("island_ownership")))==digest
