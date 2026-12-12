extends SceneTree
## Run only in the isolated recovery-v2 APPDATA after its actual first-owner
## exchange. For a two-owner test, use the explicit staged GM acquisition
## on that same isolated slot and continue after the committed restart.
const PROGRESS=preload("res://scripts/world/continental_progress.gd")
const RES=preload("res://scripts/world/island_ownership_reservations.gd")
const GM=preload("res://scripts/debug/gm_commands.gd")
const PATH:="user://recovery-v2-player.json"
const LEDGER=preload("res://scripts/world/island_ownership_ledger.gd")
const TOPOLOGY=preload("res://scripts/world/island_regional_topology.gd")
const LOGICAL=preload("res://scripts/world/logical_world_coordinates.gd")
const TRANS=preload("res://scripts/world/island_owner_transition_store.gd")
const CRASH_ORACLE:="user://owner-append-crash-oracle.json"
const CRASH_STAGES:=["before_intent","intent","backup","primary","marker"]
const CAVE_ACTIVATION=preload("res://scripts/world/island_cave_activation.gd")
const CAVE_CANDIDATE=preload("res://scripts/world/island_cave_ownership_candidate.gd")

func _initialize()->void:
	OS.set_environment("OUTPOST_REGIONAL_SAVES","1")
	OS.set_environment("OUTPOST_NATIVE_SECTION_COLLISION","1")
	OS.set_environment("OUTPOST_MULTI_OWNER_STREAMING","1")
	if "blocked" in OS.get_cmdline_user_args(): OS.set_environment("OUTPOST_MULTI_OWNER_STREAMING","0")
	if "cave" in OS.get_cmdline_user_args() or "cave_acquire" in OS.get_cmdline_user_args():
		# The disposable permit must already exist; never manufacture it
		# on a prepared adventure slot. This lane is recovery, not acquisition.
		OS.set_environment("OUTPOST_DURABLE_CAVE_PREVIEW","1")
		OS.set_environment("OUTPOST_NATIVE_CAVE_PRESENTATION","1")
	if "cave_acquire" in OS.get_cmdline_user_args(): OS.set_environment("OUTPOST_CAVE_OWNER_CANDIDATE","1")
	if "cave_blocked" in OS.get_cmdline_user_args():
		OS.set_environment("OUTPOST_DURABLE_CAVE_PREVIEW","0")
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
	if "append_verify" in OS.get_cmdline_user_args() and not _verify_append_disk():
		_fail("Append crash disk recovery did not match actual publication boundary"); return
	var checkpoint:=PROGRESS.load_progress(PATH,false)
	var owner:=RES.decode(checkpoint.get("island_ownership"))
	if not owner.ok or owner.areas.is_empty() or not PROGRESS.ownership_pending_or_committed(PATH):
		_fail("Prepare the actual isolated exchange checkpoint first"); return
	var multi:bool="multi" in OS.get_cmdline_user_args()
	if multi and owner.areas.size()<2:
		_fail("Prepare a second committed owner using the staged handoff"); return
	var blocked:bool="blocked" in OS.get_cmdline_user_args() or "cave_blocked" in OS.get_cmdline_user_args()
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
		print("LIVE CAVE BLOCKED PASS" if "cave_blocked" in OS.get_cmdline_user_args() else "LIVE MULTI OWNER BLOCKED PASS")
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
	if "append_verify" in OS.get_cmdline_user_args():
		if owner.areas.size()==2:
			if not await _exercise_multi(game,world,checkpoint,owner.areas):
				_fail("Recovered append owners did not admit travel"); return
		else:
			var source:=_relocation_source(game,world,owner.areas)
			if not source.is_finite() or not world.queue_teleport(source):
				_fail("Pre-intent owner landing rejected"); return
			if not await _wait(func()->bool: return not world.pending_teleport.is_finite(),90.0) or not await _await_native_floor(game,world,source,0.75,"pre-intent owner"):
				_fail("Pre-intent owner native floor missing"); return
			if not game._save():
				_fail("Pre-intent ordinary save rejected"); return
		print("LIVE OWNER APPEND RESTART PASS ",_crash_stage()," owners=",owner.areas.size())
		game.queue_free()
		await process_frame
		quit(0)
		return
	if "cave_acquire" in OS.get_cmdline_user_args():
		await _acquire_cave(game,world,checkpoint)
		return
	if "acquire_surface" in OS.get_cmdline_user_args():
		await _acquire_surface(game,world,checkpoint)
		return
	if "walk_multi" in OS.get_cmdline_user_args() or "walk_legacy" in OS.get_cmdline_user_args():
		if owner.areas.size()!=2 or not await _walk_natural_seam(game,world,checkpoint,owner.areas,"walk_multi" in OS.get_cmdline_user_args()):
			_fail("Physical ownership seam traversal failed"); return
		game.queue_free()
		await process_frame
		quit(0)
		return
	if "multi_travel" in OS.get_cmdline_user_args() or "multi_resume" in OS.get_cmdline_user_args():
		if owner.areas.size()!=2 or int(checkpoint.island_ownership.version)!=3:
			_fail("Scoped two-owner checkpoint required"); return
		if not await _exercise_multi(game,world,checkpoint,owner.areas):
			_fail("Two-owner travel/restart gate failed"); return
		game.queue_free()
		await process_frame
		quit(0)
		return
	if "cave" in OS.get_cmdline_user_args():
		if not await _exercise_cave_recovery(game,world,checkpoint):
			_fail("Live native cave recovery contract failed"); return
		print("LIVE DRY CAVE RECOVERY PASS ",owner.areas)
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

# The append API needs all old columns closed and actual legacy chunks
# resident for the new footprint. Choose a dry approach on its far edge,
# away from both reservations. No direct hero transform or forged ledger.
# Actual original/worker cave proposal, original loaded coverage and
# off-tree native meshes. No manually constructed receipt or terrain.
func _acquire_cave(game,world,checkpoint:Dictionary)->void:
	var previous:=LEDGER.from_record(game.island_recovery_record)
	var owner:=RES.decode(game.island_recovery_record)
	if not owner.ok or owner.areas.size()!=1 or not LEDGER.migration_valid(LEDGER.from_record(checkpoint.get("island_ownership")),previous):
		_fail("Cave acquisition requires actual migrated first owner"); return
	if not CAVE_ACTIVATION.enabled():
		_fail("Explicit isolated cave preview permit required"); return
	var island=world.terrain.archipelago
	if island.mine==null or island.mine.access==null or island.terrain.caves.natural==null:
		_fail("Original cave/mine topology not hydrated"); return
	var first:Rect2i=owner.areas[0]
	var corners:Dictionary={}
	for cell:Vector2i in island.terrain.caves.natural.ceilings:
		corners[Vector2i(floori(cell.x/48.0)*48,floori(cell.y/48.0)*48)]=true
	var ordered:Array=corners.keys()
	ordered.sort_custom(func(a:Vector2i,b:Vector2i)->bool: return a.x<b.x if a.x!=b.x else a.y<b.y)
	for corner:Vector2i in ordered:
		var area:=Rect2i(corner,Vector2i(48,48))
		if area.intersects(first): continue
		var proposal:=TOPOLOGY.propose_cave_add(island.terrain,world.stream.streamer.world.island_source,game.island_recovery_record,world.stream.island_topology_binding,area,island.mine.access.footprint)
		var plan:=CAVE_CANDIDATE.describe(island.terrain,area,island.mine.access.footprint,world.stream.island_topology_binding,world.stream.MAX_VISIBLE)
		print("CAVE geography area=",area," proposal=",not proposal.is_empty()," candidate=",not plan.is_empty()," sections=",plan.get("sections",[]).size())
		if proposal.is_empty() or plan.is_empty(): continue
		var approaches:=_surface_approaches(game,world,first,area)
		for at:Vector3 in approaches:
			if not world.queue_teleport(at): continue
			if not await _wait(func()->bool: return not world.pending_teleport.is_finite(),60.0):
				_fail("Cave acquisition approach timed out"); return
			if world.hero_world_position().distance_to(at)>0.75: continue
			game.controls.cancel()
			if not await _wait(func()->bool:
				if not game.hero.is_on_floor() or game.hero.swimming or not world.island_handoff_actor_safe(first) or not world.island_handoff_actor_safe(area,true) or not world.stream.recovery_pins.is_empty(): return false
				for col:Vector2i in world.column_recovery.adapter.model.columns:
					if world.column_recovery.adapter.model.state(col)!=world.column_recovery.ADAPTER.RESIDENCY.CLOSED: return false
				return not island.section_handoff_coverage(area,world.stream,plan).is_empty(),12.0):
				print("CAVE approach rejected ",at," actor_safe=",world.island_handoff_actor_safe(area,true)," coverage=",not island.section_handoff_coverage(area,world.stream,plan).is_empty()," pins=",world.stream.recovery_pins.size())
				continue
			if not world.stage_cave_owner_candidate(area):
				print("CAVE stage rejected area=",area," visible=",world.stream.visible_sections.size()," candidate_sections=",plan.sections.size())
				continue
			if not await _wait(func()->bool: return world.cave_owner_candidate_ready(),90.0):
				print("CAVE preparation status=",world.cave_candidate_status," prepared=",world.stream.owner_handoff.get("prepared",{}).size()," data=",world.stream.owner_handoff.get("data",{}).size()," expected=",plan.sections.size())
				_fail("Native cave candidate failed complete occupancy/native proof"); return
			if LEDGER.digest(LEDGER.from_record(PROGRESS.load_progress(PATH,false).get("island_ownership")))!=LEDGER.digest(previous):
				_fail("Cave staging modified durable predecessor"); return
			# The production cave commit leaves original scene geometry
			# intact and freezes gameplay until restart.
			var legacy:Array=world.island_handoff_plan.retire.duplicate()
			if not world.publish_cave_owner():
				_fail("Production cave publication rejected"); return
			if not world.extension_restart_required or game._save(false):
				_fail("Cave acquisition failed to close further saves"); return
			for node:Node in legacy:
				if not is_instance_valid(node) or not node.is_inside_tree() or node.is_queued_for_deletion():
					_fail("Cave commit retired original geometry before restart"); return
			var next:=LEDGER.from_record(PROGRESS.load_progress(PATH,false).get("island_ownership"))
			if not LEDGER.transition_valid(previous,next) or LEDGER.digest(next)!=LEDGER.digest(proposal) or not RES.has_cave_receipts(LEDGER.to_record(next)):
				_fail("Cave durable receipt mismatch"); return
			print("LIVE CAVE ACQUIRE PASS area=",area," digest=",LEDGER.digest(next)," retained=",legacy.size())
			quit(0)
			return
	_fail("No eligible live dry cave acquisition approach")

func _acquire_surface(game,world,checkpoint:Dictionary)->void:
	var original:=LEDGER.from_record(checkpoint.get("island_ownership"))
	var previous:=LEDGER.from_record(game.island_recovery_record)
	var decoded:=RES.decode(game.island_recovery_record)
	if not decoded.ok or decoded.areas.size()!=1 or not LEDGER.migration_valid(original,previous):
		_fail("Actual first-owner scoped migration did not complete"); return
	var first:Rect2i=decoded.areas[0]
	var island=world.terrain.archipelago
	for edge:Vector2i in [Vector2i.LEFT,Vector2i.DOWN,Vector2i.UP,Vector2i.RIGHT]:
		var area:=Rect2i(first.position+edge*48,first.size)
		var proposal:=TOPOLOGY.propose_scoped_add(island.terrain,world.stream.streamer.world.island_source,game.island_recovery_record,world.stream.island_topology_binding,area)
		if proposal.is_empty(): continue
		var cave_conflict:=false
		for cave:Vector2i in island.terrain.caves.floors:
			if area.grow(3).has_point(cave): cave_conflict=true; break
		if cave_conflict: continue
		# Demand an actual dry surface inside the prospective new owner.
		var interior:=_relocation_source(game,world,[area])
		if not interior.is_finite(): continue
		var approaches:=_surface_approaches(game,world,first,area)
		var found:=false
		var attempted:=0
		for at:Vector3 in approaches:
			if attempted>=12: break
			attempted+=1
			print("MULTI APPROACH attempt=",attempted," area=",area," at=",at)
			if not world.queue_teleport(at):
				print("MULTI APPROACH queue refused status=",world.arrival_status())
				continue
			if not await _wait(func()->bool: return not world.pending_teleport.is_finite(),30.0):
				_fail("Candidate approach timed out"); return
			if world.hero_world_position().distance_to(at)>0.75:
				print("MULTI APPROACH resolved elsewhere ",world.hero_world_position())
				continue
			game.controls.cancel()
			if not await _wait(func()->bool: return _surface_approach_ready(game,world,first,area),8.0):
				print("MULTI APPROACH not ready ",_surface_approach_receipt(game,world,first,area))
				continue
			print("MULTI OWNER candidate=",area," approach=",at," visible=",world.stream.visible_sections.size())
			if not world.stage_additional_owner(area):
				print("MULTI APPROACH stage rejected ",_surface_approach_receipt(game,world,first,area))
				continue
			found=true
			break
		if not found: continue
		if not await _wait(func()->bool: return world.island_handoff_ready_to_commit(),90.0):
			_fail("Staged second-owner native publication did not become ready"); return
		if LEDGER.digest(LEDGER.from_record(PROGRESS.load_progress(PATH,false).get("island_ownership")))!=LEDGER.digest(previous):
			_fail("Staging changed durable predecessor"); return
		# Production transaction freezes the scene and queues return to title.
		# Inspect synchronously, before that deferred transition runs.
		var crash:=_crash_stage()
		if not crash.is_empty():
			if not OS.is_debug_build() or FileAccess.file_exists(CRASH_ORACLE):
				_fail("Crash lane requires fresh isolated debug slot"); return
			TRANS.acquisition_test_observer=_observe_append.bind(crash)
		var committed:bool=world.publish_additional_owner()
		TRANS.acquisition_test_observer=Callable()
		if not crash.is_empty():
			_fail("Requested append termination not reached: "+crash); return
		if not committed:
			_fail("Production second-owner commit/retirement rejected"); return
		if not world.extension_restart_required or game._save(false):
			_fail("Committed extension did not freeze ordinary saves"); return
		var next:=LEDGER.from_record(PROGRESS.load_progress(PATH,false).get("island_ownership"))
		if not LEDGER.transition_valid(previous,next) or LEDGER.digest(next)!=LEDGER.digest(proposal):
			_fail("Durable append did not preserve original receipt"); return
		print("LIVE MULTI OWNER ACQUIRE PASS ",next.areas," digest=",LEDGER.digest(next))
		quit(0)
		return
	_fail("No eligible adjacent natural surface footprint/approach with closed old columns")

func _crash_stage()->String:
	for stage:String in CRASH_STAGES:
		if stage in OS.get_cmdline_user_args(): return stage
	return ""

# Observe the actual bytes chosen by production, not a reconstructed
# checkpoint. Flush the test oracle before killing this isolated process.
func _observe_append(stage:String,path:String,payload:String,target:String)->void:
	if stage=="before_intent":
		var previous:=FileAccess.get_file_as_string(path)
		var backup:=FileAccess.get_file_as_string(path+".bak")
		var oracle:=FileAccess.open(CRASH_ORACLE,FileAccess.WRITE)
		if oracle==null:
			_fail("Cannot write crash oracle"); return
		oracle.store_string(JSON.stringify({"stage":target,"previous":previous,"backup":backup,"next":payload}))
		oracle.flush()
		oracle.close()
	if stage!=target: return
	if not FileAccess.file_exists(CRASH_ORACLE):
		_fail("Missing crash oracle before termination"); return
	print("LIVE OWNER APPEND TERMINATING ",stage)
	OS.kill(OS.get_process_id())

# Read raw disk state BEFORE calling any loader that can replay intent.
# For durable boundaries, exact intent bytes must survive recovery. For
# pre-intent, no new receipt is allowed and both old files stay unchanged.
func _verify_append_disk()->bool:
	var stage:=_crash_stage()
	var oracle:Variant=JSON.parse_string(FileAccess.get_file_as_string(CRASH_ORACLE))
	if stage.is_empty() or not oracle is Dictionary or oracle.get("stage")!=stage: return false
	var previous:String=oracle.previous
	var backup:String=oracle.backup
	var payload:String=oracle.next
	var main_now:=FileAccess.get_file_as_string(PATH)
	var backup_now:=FileAccess.get_file_as_string(PATH+".bak")
	var intent_path:=TRANS._scoped_add_intent(PATH,2)
	var marker_path:=TRANS._scoped_add_marker(PATH,2)
	var old_record:Variant=JSON.parse_string(previous)
	var new_record:Variant=JSON.parse_string(payload)
	if not old_record is Dictionary or not new_record is Dictionary: return false
	var old_ledger:=LEDGER.from_record(old_record.get("island_ownership"))
	var next_ledger:=LEDGER.from_record(new_record.get("island_ownership"))
	if not LEDGER.transition_valid(old_ledger,next_ledger): return false
	if stage=="before_intent":
		if FileAccess.file_exists(intent_path) or FileAccess.file_exists(marker_path) or main_now!=previous or backup_now!=backup: return false
		var prior:=PROGRESS.load_progress(PATH,false)
		return LEDGER.digest(LEDGER.from_record(prior.get("island_ownership")))==LEDGER.digest(old_ledger)
	var intent_bytes:=FileAccess.get_file_as_string(intent_path)
	var envelope:Variant=JSON.parse_string(intent_bytes)
	if not TRANS._same_envelope(envelope,LEDGER.make_intent(old_ledger,next_ledger,payload)): return false
	if stage=="intent" and (main_now!=previous or backup_now!=backup): return false
	if stage=="backup" and (main_now!=previous or backup_now!=payload): return false
	if stage in ["primary","marker"] and (main_now!=payload or backup_now!=payload): return false
	if FileAccess.file_exists(marker_path)!=(stage=="marker"): return false
	if stage=="marker" and FileAccess.get_file_as_string(marker_path)!=intent_bytes.sha256_text(): return false
	var restored:=PROGRESS.load_progress(PATH,false)
	if LEDGER.digest(LEDGER.from_record(restored.get("island_ownership")))!=LEDGER.digest(next_ledger): return false
	if FileAccess.get_file_as_string(PATH)!=payload or FileAccess.get_file_as_string(PATH+".bak")!=payload or FileAccess.get_file_as_string(marker_path)!=intent_bytes.sha256_text(): return false
	print("LIVE OWNER APPEND DISK PASS ",stage," exact checkpoint and marker")
	return true

# Search the intersection of the original 12-block legacy chunk window
# and the safe exterior of both owners. The previous west-edge-only
# strip was mostly ocean; north/south approaches are equally legitimate.
# Existing column prefetch uses a Chebyshev radius of two 16-block columns.
# Prefer dry positions outside that radius, not forced barrier closure.
func _surface_approaches(game,world,first:Rect2i,area:Rect2i)->Array[Vector3]:
	var island=world.terrain.archipelago
	var radius:int=island._active_radius()
	var chunk:int=island.CHUNK
	var span:=radius*chunk
	var last:=area.end-Vector2i(chunk,chunk)
	var low:=last-Vector2i(span,span)
	var high:=area.position+Vector2i(span+chunk,span+chunk)
	var per_chunk:Dictionary={}
	var exterior:=0
	var dry:=0
	var away:=0
	var available:=0
	for x:int in range(maxi(low.x,-384),mini(high.x,384)):
		for z:int in range(maxi(low.y,-384),mini(high.y,384)):
			var cell:=Vector2i(x,z)
			if first.grow(4).has_point(cell) or area.grow(4).has_point(cell): continue
			exterior+=1
			var h:int=island.terrain.height_at(x,z)
			if h<1 or island.terrain.caves.has_cave(x,z): continue
			if not island.terrain.is_solid(x,h-1,z) or island.terrain.is_solid(x,h,z) or island.terrain.is_solid(x,h+1,z) or island.terrain.is_solid(x,h+2,z): continue
			dry+=1
			var col:=Vector2i(floori(x/16.0),floori(z/16.0))
			var close:=false
			for owned:Vector2i in world.column_recovery.adapter.model.columns:
				if maxi(absi(col.x-owned.x),absi(col.y-owned.y))<=2:
					close=true
					break
			if close: continue
			away+=1
			var at:=Vector3(x+0.5,h+0.05,z+0.5)
			if not game.prop_placement.available(at,0.5): continue
			available+=1
			# Prefer two dry level adjacent columns for reliable footing.
			var neighbour:=false
			for dir:Vector2i in [Vector2i.LEFT,Vector2i.RIGHT,Vector2i.UP,Vector2i.DOWN]:
				if island.terrain.height_at(x+dir.x,z+dir.y)==h and not island.terrain.caves.has_cave(x+dir.x,z+dir.y):
					neighbour=true
					break
			if not neighbour: continue
			var key:Vector2i=island._cell_at(at)
			var rows:Array=per_chunk.get(key,[])
			rows.append(at)
			per_chunk[key]=rows
	var result:Array[Vector3]=[]
	# Round-robin the viable legacy chunks so a local prop or NPC
	# cannot consume the whole bounded runtime probe budget.
	var keys:Array=per_chunk.keys()
	keys.sort_custom(func(a:Vector2i,b:Vector2i)->bool:
		return a.distance_squared_to(area.get_center())<b.distance_squared_to(area.get_center()) if a.distance_squared_to(area.get_center())!=b.distance_squared_to(area.get_center()) else (a.x<b.x if a.x!=b.x else a.y<b.y))
	for i:int in range(12):
		for key:Vector2i in keys:
			var rows:Array=per_chunk[key]
			if i>=rows.size(): continue
			# Spread samples within a chunk rather than walking one row.
			var index:int=floori(float(i)*float(rows.size())/float(mini(rows.size(),12)))
			result.append(rows[index])
			if result.size()>=12: break
		if result.size()>=12: break
	print("MULTI APPROACH geography area=",area," window=",Rect2i(low,high-low)," exterior=",exterior," dry=",dry," outside_prefetch=",away," available=",available," viable_chunks=",keys.size()," attempts=",result.size())
	return result

func _surface_approach_receipt(game,world,first:Rect2i,area:Rect2i)->Dictionary:
	var states:Dictionary={}
	for col:Vector2i in world.column_recovery.adapter.model.columns:
		states[col]=world.column_recovery.adapter.model.state(col)
	return {"at":world.hero_world_position(),"grounded":game.hero.is_on_floor(),"swimming":game.hero.swimming,"first_safe":world.island_handoff_actor_safe(first),"second_safe":world.island_handoff_actor_safe(area),"recovery_pins":world.stream.recovery_pins.size(),"states":states,"legacy_coverage":not world.terrain.archipelago.section_handoff_coverage(area,world.stream).is_empty(),"legacy_chunks":world.terrain.archipelago.loaded_chunk_count()}

func _surface_approach_ready(game,world,first:Rect2i,area:Rect2i)->bool:
	if not game.hero.is_on_floor() or game.hero.swimming or not world.island_handoff_actor_safe(first) or not world.island_handoff_actor_safe(area): return false
	if not world.stream.recovery_pins.is_empty(): return false
	for col:Vector2i in world.column_recovery.adapter.model.columns:
		if world.column_recovery.adapter.model.state(col)!=world.column_recovery.ADAPTER.RESIDENCY.CLOSED: return false
	return not world.terrain.archipelago.section_handoff_coverage(area,world.stream).is_empty()

# Test actual short terrain-following paths, not an eight-cell flat strip.
# A seam route has two interior and two exterior cells, with a maximum
# one-block step and swept headroom. Prefer flat, then modest relief.
func _seam_candidates(game,world,areas:Array,multi:bool)->Array:
	var island=world.terrain.archipelago
	var candidates:Array=[]
	for area:Rect2i in areas:
		for edge:Vector2i in [Vector2i.LEFT,Vector2i.RIGHT,Vector2i.UP,Vector2i.DOWN]:
			var other:=Rect2i(area.position+edge*48,area.size)
			if multi!=(other in areas): continue
			for along:int in range(3,45):
				var cell:=area.position+Vector2i(47 if edge.x>0 else 0,along) if edge.x!=0 else area.position+Vector2i(along,47 if edge.y>0 else 0)
				var route:Array[Vector3]=[]
				var relief:=0
				var prior:=0
				for offset:int in range(-1,3):
					var p:=cell+edge*offset
					var h:int=island.terrain.height_at(p.x,p.y)
					if h<1 or island.terrain.caves.has_cave(p.x,p.y) or not island.terrain.is_solid(p.x,h-1,p.y): break
					if island.terrain.is_solid(p.x,h,p.y) or island.terrain.is_solid(p.x,h+1,p.y) or island.terrain.is_solid(p.x,h+2,p.y): break
					if not route.is_empty():
						if absi(h-prior)>1: break
						var upper:int=maxi(h,prior)
						var prev:=p-edge
						if island.terrain.is_solid(prev.x,upper+1,prev.y) or island.terrain.is_solid(p.x,upper+1,p.y): break
						relief+=absi(h-prior)
					var at:=Vector3(p.x+0.5,h+0.05,p.y+0.5)
					if not game.prop_placement.available(at,0.5): break
					route.append(at)
					prior=h
				if route.size()!=4: continue
				candidates.append({"route":route,"relief":relief,"area":area,"edge":edge})
	candidates.sort_custom(func(a:Dictionary,b:Dictionary)->bool:
		if a.relief!=b.relief: return a.relief<b.relief
		var p:Vector3=a.route[0]
		var q:Vector3=b.route[0]
		return p.x<q.x if p.x!=q.x else p.z<q.z)
	return candidates

# The seam contract is physical cell occupation, not sub-cell click
# precision. Require the complete capsule to be inside the expected
# ownership domain and the floor to be the exact published collider.
# Original island chunks may ALSO use Voxel Tools collision.
func _seam_owner_at(areas:Array,at:Vector3)->int:
	for index:int in range(areas.size()):
		if areas[index].has_point(Vector2i(floori(at.x),floori(at.z))): return index
	return -1

func _seam_floor_receipt(game,world,at:Vector3,native:bool)->Dictionary:
	var actual:Vector3=world.hero_world_position()
	var island=world.terrain.archipelago
	var areas:Array=island.owned_areas
	var expected_owner:=_seam_owner_at(areas,at)
	var actual_owner:=_seam_owner_at(areas,actual)
	var cell_match:=Vector2i(floori(actual.x),floori(actual.z))==Vector2i(floori(at.x),floori(at.z))
	var capsule_clear:=true
	for dx:float in [-0.4,0.4]:
		for dz:float in [-0.4,0.4]:
			if _seam_owner_at(areas,actual+Vector3(dx,0,dz))!=expected_owner: capsule_clear=false
	var ray:=PhysicsRayQueryParameters3D.create(world.scene_position(actual+Vector3.UP*0.6),world.scene_position(actual-Vector3.UP*0.6),game.hero.collision_mask,[game.hero.get_rid()])
	var hit:=root.world_3d.direct_space_state.intersect_ray(ray)
	var body:Variant=hit.get("collider")
	var correct_body:=false
	var normal:Vector3=hit.get("normal",Vector3.ZERO)
	var floor_error:float=absf(world.world_position(hit.position).y-actual.y) if not hit.is_empty() else INF
	var actual_floor:=Vector3i(floori(actual.x),floori(actual.y+0.15)-1,floori(actual.z))
	var expected_y:=absf(actual.y-at.y)<0.18
	var physical:=false
	var voxel_tools:=false
	var collider_name:=""
	if is_instance_valid(body):
		physical=body.get_meta("physical_voxel_section",false)
		voxel_tools=body.get_meta("voxel_tools_collision",false)
		collider_name=str(body.name)
		if native:
			var section:Vector3i=world.STORE.section_of(actual_floor)
			var key:String=world._key(section)
			correct_body=physical and voxel_tools and world.stream.publisher.residents.get(key)==body.get_parent() and world.stream.is_physics_ready(section)
		else:
			var chunk:Vector2i=island._cell_at(actual)
			correct_body=not physical and collider_name.begins_with("IslandCollision_") and body in island._loaded.get(chunk,[])
	var receipt:Dictionary={"actual":actual,"goal":at,"click_error":actual.distance_to(at),"same_cell":cell_match,"expected_owner":expected_owner,"actual_owner":actual_owner,"capsule_clear":capsule_clear,"grounded":game.hero.is_on_floor(),"swimming":game.hero.swimming,"normal":normal,"floor_error":floor_error,"expected_y":expected_y,"collider":collider_name,"physical":physical,"voxel_tools":voxel_tools,"correct_body":correct_body}
	receipt["ready"]=cell_match and expected_y and actual_owner==expected_owner and (expected_owner>=0)==native and capsule_clear and receipt.grounded and not receipt.swimming and not world.pending_teleport.is_finite() and normal.y>=0.7 and floor_error<0.18 and correct_body and world._home_ready(actual,actual)
	return receipt

func _seam_walk_leg(game,world,goal:Vector3,native:bool)->bool:
	var deadline:=Time.get_ticks_msec()+30000
	var repath:=0
	while Time.get_ticks_msec()<deadline:
		var receipt:=_seam_floor_receipt(game,world,goal,native)
		# Require the actual click route to finish as well as the ownership
		# receipt. Do not cancel a successful walk at first cell entry.
		if receipt.ready and float(receipt.click_error)<0.15 and not game.controls.navigating and not game.hero.interaction_moving:
			print("SEAM FLOOR ",receipt)
			return true
		if world.pending_teleport.is_finite() or not world.column_recovery._owner_current() or world.stream.visible_sections.size()>world.stream.MAX_VISIBLE: return false
		# Same production click planner as an ordinary player. Allow
		# speculative streaming to finish before retrying a rejected path.
		if not game.controls.navigating and Time.get_ticks_msec()>=repath:
			game.controls.move_to(world.scene_position(goal))
			repath=Time.get_ticks_msec()+350
		await physics_frame
	game.controls.cancel()
	print("SEAM WALK stopped ",_seam_floor_receipt(game,world,goal,native)," status=",world.arrival_status())
	return false

func _walk_natural_seam(game,world,checkpoint:Dictionary,areas:Array,multi:bool)->bool:
	var candidates:=_seam_candidates(game,world,areas,multi)
	print("SEAM geography candidates=",candidates.size()," multi=",multi)
	if candidates.is_empty(): return false
	var selected:Dictionary=candidates[0]
	var route:Array=selected.route
	var start:Vector3=route[0]
	print("SEAM selected ",selected)
	if not world.queue_teleport(start): return false
	if not await _wait(func()->bool: return not world.pending_teleport.is_finite(),90.0): return false
	if not await _await_native_floor(game,world,start,0.40,"seam start"): return false
	# Only the approach above may teleport. First require a continuous
	# click route into the opposite interior and back, then exercise
	# the stricter boundary-adjacent stop/return sequence as well.
	for index:int in [3,0,1,2,3,2,1,0]:
		var goal:Vector3=route[index]
		var native:bool=multi or index<2
		if not await _seam_walk_leg(game,world,goal,native): return false
		print("SEAM WALK floor=",goal," native=",native," actual=",world.hero_world_position())
	if not game._save(): return false
	var saved:=PROGRESS.load_progress(PATH,false)
	if LEDGER.digest(LEDGER.from_record(saved.get("island_ownership")))!=LEDGER.digest(LEDGER.from_record(checkpoint.get("island_ownership"))): return false
	if LOGICAL.decode_cell(saved.get("mainland_surface_cell"))!=[floori(start.x),floori(start.y),floori(start.z)]: return false
	print("LIVE PHYSICAL SEAM PASS multi=",multi)
	return true

func _exercise_multi(game,world,checkpoint:Dictionary,areas:Array)->bool:
	var expected:=LEDGER.digest(LEDGER.from_record(checkpoint.get("island_ownership")))
	var source:=_relocation_source(game,world,[areas[0]])
	var target:=_relocation_source(game,world,[areas[1]])
	if not source.is_finite() or not target.is_finite():
		return _relocation_failed(world,"missing dry landing inside one committed owner")
	if "multi_resume" in OS.get_cmdline_user_args():
		var saved_cell:=LOGICAL.decode_cell(checkpoint.get("mainland_surface_cell"))
		if saved_cell.size()!=3: return _relocation_failed(world,"missing durable return cell")
		var saved:=Vector3(saved_cell[0]+0.5,saved_cell[1]+0.05,saved_cell[2]+0.5)
		if not areas[0].has_point(Vector2i(saved_cell[0],saved_cell[2])) or not await _await_native_floor(game,world,saved,0.75,"multi restart"):
			return _relocation_failed(world,"saved owner did not recover native floor on boot")
		print("LIVE MULTI OWNER RESUME PASS ",saved)
		return true
	for at:Vector3 in [source,target,source]:
		if not world.queue_teleport(at): return _relocation_failed(world,"multi-owner arrival rejected")
		if not await _wait(func()->bool: return not world.pending_teleport.is_finite(),90.0): return _relocation_failed(world,"multi-owner arrival timed out")
		if not await _await_native_floor(game,world,at,0.75,"multi owner"): return _relocation_failed(world,"multi-owner native floor missing")
		if not world.column_recovery._owner_current() or world.stream.visible_sections.size()>world.stream.MAX_VISIBLE: return _relocation_failed(world,"multi-owner identity or cap changed")
		for key:String in world._collect(at,at):
			if not world.stream.actor_sections.has(key): return _relocation_failed(world,"multi-owner actor pin missing")
		if not game._save(): return _relocation_failed(world,"multi-owner checkpoint rejected")
		var disk:=PROGRESS.load_progress(PATH,false)
		if LEDGER.digest(LEDGER.from_record(disk.get("island_ownership")))!=expected or LOGICAL.decode_cell(disk.get("mainland_surface_cell"))!=[floori(at.x),floori(at.y),floori(at.z)]:
			return _relocation_failed(world,"multi-owner checkpoint changed receipt or cell")
	print("LIVE MULTI OWNER TRAVEL PASS ",areas)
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
