extends RefCounted
## Coordinates the real physical stream, page cache and physical barriers.
## No scene ownership acquisition, inventory writes or default activation.
## CODEX REVIEW: this lane must remain exclusive with whole-area recovery.
## The durable owner/legacy retirement adapter must call configure only
## after its actual commit and install the all-closed barrier node before
## any old area barrier is removed. All calls on the physics coordinator.
const RESIDENCY=preload("res://scripts/world/island_column_residency.gd")
const BARRIERS=preload("res://scripts/world/island_column_barriers.gd")
const STREAM=preload("res://scripts/world/voxel_physical_stream.gd")
const COVERAGE=preload("res://scripts/world/island_column_coverage.gd")
const PAGES=preload("res://scripts/world/voxel_region_pages.gd")
const LEDGER=RESIDENCY.LEDGER
var model:=RESIDENCY.new()
var stream:STREAM
var barriers:BARRIERS
var actor_clear:Callable
var owner_current:Callable
var last_pins:Dictionary={}
var last_plan:Dictionary={}
var configured:=false

func configure(physical:STREAM,walls:BARRIERS,record:Variant,clearance:Callable,ownership_current:Callable)->bool:
	if configured or not is_instance_valid(physical) or not physical.initialized or not is_instance_valid(walls) or not walls.is_inside_tree(): return false
	if not clearance.is_valid() or not ownership_current.is_valid() or not ownership_current.call(): return false
	if physical.region_cache==null or physical.island_topology_binding.is_empty() or not physical.island_topology_current() or not physical.native_section_collision_enabled: return false
	if not physical.recovery_pins.is_empty() or not physical.owner_handoff.is_empty() or not physical.staged_edit.is_empty(): return false
	var coverage:=COVERAGE.from_stream(physical,record)
	if coverage.is_empty() or not model.configure(record,coverage,physical.MAX_VISIBLE): return false
	# Initial closed columns may not contain actors. Also require the
	# durable owner callback to verify exact retired legacy scene identity.
	for col:Vector2i in model.columns:
		if not clearance.call(col): return false
	if not walls.configure(model.columns): return false
	stream=physical
	barriers=walls
	actor_clear=clearance
	owner_current=ownership_current
	configured=true
	return true

func _current()->bool:
	return configured and is_instance_valid(stream) and stream.is_inside_tree() and is_instance_valid(barriers) and barriers.is_inside_tree() and stream.initialized and stream.island_topology_current() and stream.recovery_pins==last_pins and owner_current.is_valid() and bool(owner_current.call())

## Check actual page residency for this column and all horizontal face
## neighbours. Stream.show_section admits these pages and retains them.
## Do not re-admit a missing page during barrier removal: fail closed.
func _pages_current(col:Vector2i)->bool:
	if stream.region_cache==null: return false
	for offset:Vector2i in [Vector2i.ZERO,Vector2i.LEFT,Vector2i.RIGHT,Vector2i.UP,Vector2i.DOWN]:
		var p:=col+offset
		var region:Array=PAGES.region_for_section(p.x,p.y)
		var k:String="%d:%d" % region
		if not stream.region_cache.resident.has(k): return false
	return true

func _native_ready(section:Vector3i)->bool:
	if not stream.is_physics_ready(section): return false
	var key:=RESIDENCY.key(section)
	var resident:Node=stream.publisher.residents.get(key)
	if not is_instance_valid(resident) or not resident.is_inside_tree() or resident.is_queued_for_deletion(): return false
	var visual:=resident.get_node_or_null("PhysicalVisual") as MeshInstance3D
	var bodies:=resident.find_children("*","StaticBody3D",true,false)
	# Existing publisher emits an empty resident for a fully occluded/air
	# section; do not demand a fabricated collider in empty space.
	if visual==null: return bodies.is_empty()
	if visual.mesh==null or visual.cast_shadow==GeometryInstance3D.SHADOW_CASTING_SETTING_OFF or bodies.size()!=1 or not bodies[0].get_meta("voxel_tools_collision",false): return false
	if bodies[0].get_child_count()!=1: return false
	var shape:=bodies[0].get_child(0) as CollisionShape3D
	return is_instance_valid(shape) and shape.shape!=null and not shape.disabled

## Actor reservations use string -> bool; recover their authoritative
## coordinates from visible_sections. Any unknown/non-island far-format
## section aborts this experimental island-only adapter, not other travel.
func _protected()->Dictionary:
	var result:Dictionary={}
	for key:String in stream.actor_sections:
		var section:Variant=stream.visible_sections.get(key)
		if not section is Vector3i or RESIDENCY.key(section)!=key: return {}
		result[key]=section
	if not stream.staged_edit.is_empty():
		for key:String in stream.staged_edit.keys_set:
			var section:Variant=stream.staged_edit.keys_set[key]
			if not section is Vector3i or RESIDENCY.key(section)!=key: return {}
			result[key]=section
	return {"sections":result}

func _publish_pins()->bool:
	var next:=model.pins()
	var held:Array[Vector3i]=[]
	for section:Vector3i in next.values(): held.append(section)
	if not stream.set_recovery_pins(held): return false
	last_pins=next
	return true

## Reserve the full mandatory union before speculative requests. Existing
## hide_section enforces actor, edit, temporary-impact and handoff pins;
## never forcibly unload a declined candidate. Current visible cap stays 32.
func _request_pins(keep:Dictionary)->bool:
	var requested:=model.pins()
	var union:=keep.duplicate()
	union.merge(requested)
	if union.size()>stream.MAX_VISIBLE: return false
	var missing:=0
	for key:String in union:
		if not stream.visible_sections.has(key): missing+=1
	var excess:int=stream.visible_sections.size()+missing-stream.MAX_VISIBLE
	if excess>0:
		var candidates:Array=stream.visible_sections.keys()
		candidates.sort_custom(func(a:String,b:String)->bool:
			var pa:int=int(stream.priorities.get(a,0))
			var pb:int=int(stream.priorities.get(b,0))
			return pa<pb if pa!=pb else a<b)
		for key:String in candidates:
			if excess<=0: break
			if union.has(key): continue
			var section:Variant=stream.visible_sections[key]
			if section is Vector3i and stream.hide_section(section): excess-=1
	if excess>0: return false
	var ready:=true
	for section:Vector3i in requested.values():
		if not stream.show_section(section,900): ready=false
	return ready

## CODEX REVIEW: conservative one-column start/close budget per tick.
## Profile handoff latency and prioritize the actual swept target over
## radius prefetch. Required includes existing actor footprint and proposed
## swept sections from the authoritative movement controller.
func tick(focus:Vector2i,heading:Vector2,required:Dictionary,other_pins:Dictionary={},radius:int=2)->bool:
	if not _current() or not stream.owner_handoff.is_empty() or not stream.streamer.world.voxels.temporary_air.is_empty(): return false
	var protected_result:=_protected()
	if protected_result.is_empty(): return false
	var keep:Dictionary=protected_result.sections
	keep.merge(other_pins)
	keep.merge(required)
	if not model._valid_sections(keep): return false
	var plan:=model.plan(focus,heading,required,keep,radius)
	if plan.is_empty(): return false
	last_plan=plan
	var frame:=Engine.get_physics_frames()
	var closing_started:=false
	var retired:Dictionary={}
	# Complete retirement before new pins can consume the released space.
	for col:Vector2i in model.columns:
		var state:=model.state(col)
		if state==RESIDENCY.CLOSING:
			if not barriers.closed.has(col) and not closing_started:
				closing_started=true
				model.begin_close(col,frame,keep,actor_clear,barriers.install)
			if model.finish_close(col,frame,keep,actor_clear,barriers.barrier_ready):
				retired.merge(model.columns[col].sections)
		elif state!=RESIDENCY.CLOSED and not plan.columns.has(col) and not closing_started:
			closing_started=true
			model.begin_close(col,frame,keep,actor_clear,barriers.install)
	# Finalize barrier removal on a later physics frame only.
	for col:Vector2i in plan.columns:
		if model.state(col)==RESIDENCY.OPENING:
			if not model.finish_open(col,frame,_current,_pages_current,_native_ready,barriers.absent):
				# Readiness may have changed during publication. Keep pins;
				# restore the barrier when actor clearance allows.
				if frame>int(model.columns[col].frame) and not closing_started:
					closing_started=true
					model.begin_close(col,frame,keep,actor_clear,barriers.install)
	if not _publish_pins(): return false
	# The wall has synchronized and the exclusive recovery pin is gone.
	# The existing physical streamer still has final say over eviction.
	for key:String in retired:
		if not keep.has(key) and stream.visible_sections.has(key):
			stream.hide_section(retired[key])
	# Never start a new column while a close has not yet released its
	# capacity. Plan is a priority target, not permission to overcommit.
	for col:Vector2i in plan.columns:
		if model.state(col)==RESIDENCY.CLOSED and model.begin_load(col,keep,barriers.barrier_ready):
			break
	if not _publish_pins(): return false
	if not _request_pins(keep): return false
	for col:Vector2i in plan.columns:
		if model.state(col)==RESIDENCY.LOADING and model.begin_open(col,frame,_current,_pages_current,_native_ready,barriers.remove):
			break
	return true

## The existing mainland _collect() excludes island ownership. Merge
## this separate swept reservation before requesting the ordinary stream.
## A false result means wait, not permission to fall back to legacy terrain.
func request_motion(at:Vector3,to:Vector3,radius:float,ordinary:Dictionary,headroom:float=2.9)->bool:
	if not _current(): return false
	var sweep:=model.swept_sections(at,to,radius,headroom)
	if sweep.is_empty(): return false
	var needed:=ordinary.duplicate()
	needed.merge(sweep.sections)
	# No arbitrary far-world narrowing; if the sweep touches no owned
	# columns this adapter does not alter ordinary motion admission.
	if sweep.sections.is_empty(): return true
	var focus:=Vector2i(floori(at.x/16.0),floori(at.z/16.0))
	var heading:=Vector2(to.x-at.x,to.z-at.z)
	if not tick(focus,heading,needed): return false
	return motion_ready(at,to,radius,headroom)

func motion_ready(at:Vector3,to:Vector3,radius:float,headroom:float=2.9)->bool:
	return _current() and model.motion_ready(at,to,radius,_native_ready,headroom)

func edit_halo_ready(cell:Vector3i)->bool:
	return _current() and model.edit_halo_ready(cell,_native_ready)

func stats()->Dictionary:
	var result:Dictionary={"configured":configured,"pinned_sections":last_pins.size(),"planned_columns":last_plan.get("columns",{}).size(),"budget":model.budget}
	if is_instance_valid(barriers): result.merge(barriers.stats())
	return result
