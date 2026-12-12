extends RefCounted
## Opt-in restored adventure bridge for already durable island ownership.
## CODEX REVIEW: no acquisition here. The same player checkpoint must
## commit ownership before this bridge can replace the startup barriers.
const ADAPTER=preload("res://scripts/world/island_column_stream_adapter.gd")
const LEDGER=ADAPTER.LEDGER
const RES=LEDGER.RESERVATIONS
const PROGRESS=preload("res://scripts/world/continental_progress.gd")
const STORE=ADAPTER.RESIDENCY.STORE
var world:Node
var island:Node3D
var adapter=ADAPTER.new()
var record:Dictionary={}
var active:=false
var required:Dictionary={}
var request_frame:=-100
var open_columns:Dictionary={}

func start(owner:Node)->bool:
	if is_instance_valid(world) or not is_instance_valid(owner) or not owner.restoration_checkpoint or not owner.initialized: return false
	var game:Node=owner.game
	if not game.island_recovery_validated or game.island_recovery_record.is_empty(): return false
	var ledger:=LEDGER.from_record(game.island_recovery_record)
	if ledger.is_empty(): return false
	# Verify the actual committed record once at startup, not a fabricated
	# scene receipt. Legacy manually-reserved slots stay on the old path.
	if not PROGRESS.ownership_pending_or_committed(game.save_path): return false
	var checkpoint:=PROGRESS.load_progress(game.save_path,false)
	if LEDGER.digest(LEDGER.from_record(checkpoint.get("island_ownership")))!=LEDGER.digest(ledger): return false
	world=owner
	island=world.terrain.archipelago
	record=game.island_recovery_record.duplicate(true)
	if RES.has_cave_receipts(record):
		var activation=preload("res://scripts/world/island_cave_activation.gd")
		if island.natural_population==null or island.mine==null or island.mine.access==null or world.aperture==null: return false
		if not activation.record_ready(island.terrain,record,world.stream.island_topology_binding,island.mine.access.footprint) or not activation.record_ready(world.stream.streamer.world.island_source,record,world.stream.island_topology_binding,island.mine.access.footprint): return false
	if not _owner_current() or not is_instance_valid(island.recovery_barrier) or island.recovery_areas.size()!=island.owned_areas.size(): return false
	for area:Rect2i in island.owned_areas:
		if area not in island.recovery_areas: return false
	var native=preload("res://scripts/world/native_section_collision.gd").new()
	if not native.configure(): return false
	world.stream.publisher.native_collision=native
	world.stream.native_section_collision_enabled=true
	var walls=ADAPTER.BARRIERS.new()
	walls.name="NativeColumnBarriers"
	island.add_child(walls)
	if not adapter.configure(world.stream,walls,ledger,_actor_clear,_owner_current):
		island.remove_child(walls)
		walls.queue_free()
		return false
	return true

func _owner_current()->bool:
	if not is_instance_valid(world) or not is_instance_valid(island) or not world.game.island_recovery_validated or world.game.island_recovery_record!=record or not world.stream.island_topology_current(): return false
	var decoded:=RES.decode(record)
	if not decoded.ok or decoded.areas.size()!=island.owned_areas.size(): return false
	for area:Rect2i in decoded.areas:
		if area not in island.owned_areas: return false
	# Never release barriers over original collision/visual nodes. The
	# normal archipelago owner suppresses future legacy builds as well.
	for key:Vector2i in island._loaded:
		if not island._recovery_blocks_chunk(key): continue
		for member:Node in island._loaded[key]:
			if not is_instance_valid(member): continue
			var n:=str(member.name)
			if n.begins_with("IslandRock_") or n.begins_with("IslandShadow_") or n.begins_with("IslandCollision_") or n.begins_with("CaveCutaway_") or n.begins_with("CaveShadow_"): return false
	return true

## CODEX REVIEW: conservative padded check includes legacy NPCs that do
## not use the mainland admission system. A spatial actor index would
## avoid repeated scene walks. Keep moving capsules clear of new walls.
func _actor_clear(col:Vector2i)->bool:
	if not is_instance_valid(world) or not is_instance_valid(island) or island.section_active or not island._shown.is_empty(): return false
	var padded:=Rect2(Vector2(col*16),Vector2(16,16)).grow(3.0)
	for node:Node in world.game.find_children("*","CharacterBody3D",true,false):
		if not node is CharacterBody3D or node.is_queued_for_deletion(): continue
		var pos:Vector3=island.to_local(node.global_position)
		var end:Vector3=pos+(node as CharacterBody3D).velocity*0.25
		if RES.blocks_motion([Rect2i(col*16,Vector2i(16,16))],pos,end,3.0): return false
		if padded.has_point(Vector2(pos.x,pos.z)): return false
	return true

## All new walls must be physically synchronized before dropping the
## pre-existing area barriers. Keep closed population gates from then on.
func _activate()->bool:
	if active: return true
	if not _owner_current() or not is_instance_valid(island.recovery_barrier): return false
	for col:Vector2i in adapter.model.columns:
		if not adapter.barriers.barrier_ready(col) or not _actor_clear(col): return false
	island.column_population_gate=population_ready
	island.recovery_areas.clear()
	island._install_recovery_barrier()
	island._center=Vector2i.MAX
	active=true
	return true

func touches(at:Vector3,to:Vector3,radius:float)->bool:
	return is_instance_valid(island) and RES.blocks_motion(island.owned_areas,at,to,radius)

## Navigation-only neighbourhood: the adjacent legacy cell centre is 0.5
## blocks from the seam, plus ordinary arrival drift. Do not use this
## radius for physical admission, actor reservations or edit guards.
func ground_route_near_owner(at:Vector3,to:Vector3)->bool:
	return active and touches(at,to,1.0)

func owned_sweep(at:Vector3,to:Vector3,radius:float,headroom:float=2.9)->Dictionary:
	if not touches(at,to,radius): return {"sections":{}}
	return adapter.model.swept_sections(at,to,radius,headroom)

func note_motion(at:Vector3,to:Vector3,radius:float,headroom:float=2.9)->void:
	var sweep:=owned_sweep(at,to,radius,headroom)
	if sweep.is_empty(): return
	var frame:=Engine.get_physics_frames()
	if frame!=request_frame: required.clear()
	required.merge(sweep.sections)
	request_frame=frame

func tick(focus:Vector3,ordinary:Dictionary,heading:Vector2,hero_at:Vector3,radius:int=2)->void:
	if not _activate(): return
	var want:=ordinary.duplicate()
	if Engine.get_physics_frames()-request_frame<=2: want.merge(required)
	var actual:=owned_sweep(hero_at,hero_at,0.4)
	if actual.is_empty(): return
	want.merge(actual.sections)
	# Loading remains coordinated by the world physics tick, never input
	# callbacks. Use ordinary reservations and the existing physical cap.
	var near:=Vector2i(floori(focus.x/16.0),floori(focus.z/16.0))
	adapter.tick(near,heading,want,{},radius)
	var next:Dictionary={}
	for col:Vector2i in adapter.model.columns:
		if adapter.model.state(col)==ADAPTER.RESIDENCY.OPEN: next[col]=true
	if next!=open_columns:
		open_columns=next
		island._center=Vector2i.MAX

## An arrival must also reserve every native column intersecting the
## legacy population chunks under the destination capsule. Otherwise
## _home_ready can wait indefinitely for a chunk whose other columns
## were never requested. No speculative radius is needed for a landing.
func arrival_population_sections(at:Vector3)->Dictionary:
	var result:Dictionary={}
	if not at.is_finite() or not is_instance_valid(island): return result
	var chunks:Dictionary={}
	for offset:Vector2 in [Vector2(-0.4,-0.4),Vector2(0.4,-0.4),Vector2(-0.4,0.4),Vector2(0.4,0.4)]:
		var p:=at+Vector3(offset.x,0,offset.y)
		if island.is_land_at(p.x,p.z):
			var chunk:Vector2i=island._cell_at(p)
			chunks[chunk]=true
	for col:Vector2i in adapter.model.columns:
		var footprint:=Rect2i(col*16,Vector2i(16,16))
		for chunk:Vector2i in chunks:
			if footprint.intersects(Rect2i(chunk,Vector2i(12,12))):
				result.merge(adapter.model.columns[col].sections)
				break
	return result

func _motion_section_ready(section:Vector3i,allow_jump:bool)->bool:
	return adapter._native_ready(section) or (allow_jump and world.stream.is_jump_motion_ready(section))

func motion_ready(at:Vector3,to:Vector3,radius:float,allow_jump:bool=false,headroom:float=2.9)->bool:
	if not touches(at,to,radius): return true
	return active and adapter._current() and adapter.model.motion_ready(at,to,radius,_motion_section_ready.bind(allow_jump),headroom)

## Existing original population uses 12-unit chunks. An overlapping chunk
## must not spawn until all its owned 16-unit columns are open. Retain
## existing members during an ordinary pending edit, rather than respawn.
func population_ready(chunk:Vector2i)->bool:
	if not active or not _owner_current(): return false
	var footprint:=Rect2i(chunk,Vector2i(12,12))
	for col:Vector2i in adapter.model.columns:
		if not footprint.intersects(Rect2i(col*16,Vector2i(16,16))): continue
		if adapter.model.state(col)!=ADAPTER.RESIDENCY.OPEN: return false
		if not island._loaded.has(chunk):
			for section:Vector3i in adapter.model.columns[col].sections.values():
				if not adapter._native_ready(section): return false
	return true

## Strict before staging; during the exact existing player transaction,
## pending keys are expected. The stream's prepared revision check and
## mandatory original commit guard remain authoritative. No other pending
## edits or arbitrary unpublished colliders can pass.
func edit_coverage_current(cell:Vector3i)->bool:
	if not active or not adapter._current(): return false
	var staged:Dictionary=world.stream.staged_edit
	var own_edit:bool=staged.get("player",false) and staged.get("rows",[]).size()==1 and staged.rows[0].position==cell
	for offset:Vector3i in [Vector3i.ZERO,Vector3i.UP,Vector3i.DOWN,Vector3i.LEFT,Vector3i.RIGHT,Vector3i.FORWARD,Vector3i.BACK]:
		var section:=STORE.section_of(cell+offset)
		var col:=ADAPTER.RESIDENCY.column_of(section)
		var key:=ADAPTER.RESIDENCY.key(section)
		if adapter.model.state(col)!=ADAPTER.RESIDENCY.OPEN or not adapter.last_pins.has(key): return false
		if own_edit and staged.keys_set.has(key):
			var resident:Node=world.stream.publisher.residents.get(key)
			if not is_instance_valid(resident) or not resident.is_inside_tree() or resident.is_queued_for_deletion() or not world.stream.visible_sections.has(key): return false
		elif not adapter._native_ready(section): return false
	return true
