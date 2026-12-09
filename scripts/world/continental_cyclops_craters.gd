extends Node3D
## Completion-aware adaptation of the isolated impact planner to the live
## asynchronous streamer. Craters are memory-only overlays on base voxels.
const STORE=preload("res://scripts/world/voxel_section_store.gd")
const RULES=preload("res://scripts/world/goblin_temporary_terrain_impact.gd")
const VISUAL=preload("res://scripts/world/continental_voxel_break_visual.gd")
const MAX_ACTIVE:=16
const CRACK_TIME:=0.25
const PICKUP_RADIUS:=1.35
const RECEIPT_LIFETIME:=120.0
var world
var game: Node
var allowed: Dictionary={}
var active: Dictionary={}
var receipts: Dictionary={}
var pending: Dictionary={}
var now:=0.0
var crack_visuals: Dictionary={}
var pickups: Dictionary={}
var collected_count:=0
var restored_count:=0
var rejected_count:=0
var removed_count:=0

func setup(owner,owner_game: Node) -> void:
	world=owner
	game=owner_game
	world.stream.temporary_guard=_clearance
	world.stream.temporary_finished.connect(_completed)

func set_posts(rows: Array) -> void:
	allowed.clear()
	for marker in rows:
		if marker.get("role")!="siege_encounter": continue
		for p: Vector3i in marker.get("impact_cells",[]): allowed[p]=true

func _clearance(p: Vector3i,_remove: bool) -> bool:
	return permanent_actor_clearance(world,game,p)

## Also used by player excavation. Turning off Goblin encounters must
## not turn off mining or remove its actor/support safety contract.
static func permanent_actor_clearance(world,game:Node,p:Vector3i)->bool:
	if not is_instance_valid(world) or not is_instance_valid(game) or not game.is_inside_tree() or not is_instance_valid(game.hero): return false
	var actors: Array=game.get_tree().get_nodes_in_group("enemies")
	if is_instance_valid(game.hero): actors.append(game.hero)
	for body in actors:
		if not is_instance_valid(body) or not body is CharacterBody3D or not body.is_inside_tree(): continue
		var at: Vector3=world.world_position(body.global_position)
		if not at.is_finite(): return false
		var raw: Variant=body.get("body_radius") if "body_radius" in body else null
		var radius:=maxf(0.5,float(raw)) if raw!=null else 0.5
		var raw_h: Variant=body.get("body_height") if "body_height" in body else null
		var height:=maxf(2.0,float(raw_h)) if raw_h!=null else 2.0
		var lo:=at-Vector3(radius+0.2,1.1,radius+0.2)
		var hi:=at+Vector3(radius+0.2,height+0.2,radius+0.2)
		var block:=Vector3(p)
		if block.x<hi.x and block.x+1.0>lo.x and block.y<hi.y and block.y+1.0>lo.y and block.z<hi.z and block.z+1.0>lo.z: return false
	return true

func _eligible(p: Vector3i) -> bool:
	if not allowed.has(p) or not _clearance(p,true): return false
	var store: STORE=world.stream.streamer.world.voxels
	for q: Vector3i in [p,p+Vector3i.DOWN,p+Vector3i.UP]:
		if not world.stream.is_physics_ready(STORE.section_of(q)): return false
	if store.edits.get(STORE.section_key_at(p.x,p.y,p.z),{}).has(STORE.local_index(p)): return false
	return store.base_at_xyz(p.x,p.y,p.z)!=STORE.AIR and store.voxel_at(p+Vector3i.DOWN)!=STORE.AIR and store.voxel_at(p+Vector3i.UP)==STORE.AIR

func impact(id: String,at: Vector3,radius: float,depth: int,recovery: float) -> bool:
	if not world.active_overworld() or world.pending_teleport.is_finite() or not pending.is_empty(): return false
	if id.is_empty() or id.length()>256 or receipts.has(id) or not at.is_finite() or not is_finite(radius) or not is_finite(recovery): return false
	if depth!=1 or radius<=0.0 or radius>3.0 or recovery<=0.0 or recovery>120.0: return false
	if receipts.size()>=RULES.MAX_RECEIPTS: return false
	var choices: Array[Vector3i]=[]
	for p: Vector3i in allowed:
		if absf(float(p.y+1)-at.y)>0.65 or Vector2(p.x+0.5-at.x,p.z+0.5-at.z).length_squared()>radius*radius: continue
		if _eligible(p): choices.append(p)
	choices.sort_custom(func(a: Vector3i,b: Vector3i)->bool:return Vector3(a).distance_squared_to(at)<Vector3(b).distance_squared_to(at))
	var rows: Array[Dictionary]=[]
	var refresh: Array[Vector3i]=[]
	var affected: Dictionary={}
	for p in choices:
		if active.has(p):
			refresh.append(p)
			continue
		if active.size()+rows.size()>=MAX_ACTIVE: continue
		# Clip the outer edge if it would cross too many publication seams.
		# Do not reject every valid interior block because one is unavailable.
		var candidate:=affected.duplicate()
		var owner_section:=STORE.section_of(p)
		candidate[owner_section]=true
		for d: Vector3i in [Vector3i.LEFT,Vector3i.RIGHT,Vector3i.UP,Vector3i.DOWN,Vector3i.FORWARD,Vector3i.BACK]:
			candidate[STORE.section_of(p+d)]=true
		if candidate.size()>world.stream.MAX_EDIT_SECTIONS: continue
		var ready:=true
		for section: Vector3i in candidate:
			if not world.stream.is_physics_ready(section): ready=false
		if not ready: continue
		affected=candidate
		rows.append({"position":p,"remove":true})
	if rows.is_empty():
		if refresh.is_empty(): return false
		for p in refresh: active[p]=maxf(float(active[p]),now+recovery)
		receipts[id]=now+RECEIPT_LIFETIME
		return true
	# A single visible crack stage, before any occupancy or collider changes.
	pending={"token":0,"rows":rows,"refresh":refresh,"recovery":recovery,"receipt":id,"break_at":now+CRACK_TIME}
	for row: Dictionary in rows:
		var p: Vector3i=row.position
		var visual:=VISUAL.crack(p)
		add_child(visual)
		crack_visuals[p]=visual
	return true

func _clear_cracks() -> void:
	for visual in crack_visuals.values():
		if is_instance_valid(visual):
			visual.hide()
			visual.queue_free()
	crack_visuals.clear()

func _submit_cracked() -> void:
	if pending.is_empty() or int(pending.token)!=0: return
	if not world.active_overworld() or world.pending_teleport.is_finite():
		pending={}
		_clear_cracks()
		return
	if now<float(pending.break_at): return
	var rows: Array= pending.rows
	var token: int=world.stream.request_temporary(rows)
	if token==0:
		pending={}
		_clear_cracks()
		rejected_count+=1
		return
	pending.token=token

func _receipt(p: Vector3i) -> String:
	return "cyclops_salvage:%d:%d:%d:%d" % [world.source.geography.world_seed,p.x,p.y,p.z]

func _spawn_pickup(p: Vector3i,material_id: int) -> void:
	VISUAL.fragments(self,p,material_id)
	if game.opened_world_objects.has(_receipt(p)) or pickups.has(p): return
	var cube:=VISUAL.cube(material_id,0.28)
	cube.name="CollectibleStoneBlock"
	add_child(cube)
	cube.position=Vector3(p)+Vector3(0.5,0.32,0.5)
	pickups[p]={"node":cube,"born":now}

func _retire_pickup(p: Vector3i) -> void:
	if not pickups.has(p): return
	var cube: Node3D=pickups[p].node
	if is_instance_valid(cube):
		cube.hide()
		cube.queue_free()
	pickups.erase(p)

func _collect_pickups() -> void:
	if not world.active_overworld() or world.pending_teleport.is_finite() or not is_instance_valid(game.hero): return
	var at: Vector3=game.hero.global_position
	for p: Vector3i in pickups.keys():
		var cube: Node3D=pickups[p].node
		if not is_instance_valid(cube) or not active.has(p):
			_retire_pickup(p)
			continue
		var age:=now-float(pickups[p].born)
		cube.rotation.y=age*2.2
		cube.position.y=float(p.y)+0.32+sin(age*4.0)*0.08
		if age<0.30 or at.distance_to(cube.global_position)>PICKUP_RADIUS: continue
		if not world.stream.is_physics_ready(STORE.section_of(p)): continue
		var ray:=PhysicsRayQueryParameters3D.create(at+Vector3.UP*0.6,cube.global_position,1,[game.hero.get_rid()])
		if not get_world_3d().direct_space_state.intersect_ray(ray).is_empty(): continue
		var id:=_receipt(p)
		if game.opened_world_objects.has(id):
			_retire_pickup(p)
			continue
		if game.grant_item("stone",1)!=1: continue
		# Same RPG checkpoint as inventory; no extra reward on regeneration.
		game.opened_world_objects[id]=true
		collected_count+=1
		_retire_pickup(p)
		game._show_gather_pickup(at,"stone",1)
		game._save()

func _completed(token: int,committed: bool) -> void:
	if pending.is_empty() or int(pending.token)!=token: return
	var batch:=pending
	pending={}
	_clear_cracks()
	if not committed:
		rejected_count+=1
		return
	for row: Dictionary in batch.rows:
		var p: Vector3i=row.position
		if row.remove:
			active[p]=now+float(batch.recovery)
			removed_count+=1
			var store: STORE=world.stream.streamer.world.voxels
			_spawn_pickup(p,store.base_at_xyz(p.x,p.y,p.z))
		else:
			active.erase(p)
			restored_count+=1
			_retire_pickup(p)
		# Keep already explored floor geometry aligned with current occupancy.
		if is_instance_valid(game.map_service):
			var map_data: Variant=game.map_service.underground_map
			var upper:=p+Vector3i.UP
			var lower:=p
			if row.remove: map_data.temporary_floors[upper]=lower
			else: map_data.temporary_floors.erase(upper)
			map_data.revision+=1
			game.map_service.changed.emit()
	for p: Vector3i in batch.get("refresh",[]): active[p]=maxf(float(active[p]),now+float(batch.recovery))
	if batch.has("receipt"): receipts[batch.receipt]=now+RECEIPT_LIFETIME

func _physics_process(delta: float) -> void:
	now+=delta
	_submit_cracked()
	_collect_pickups()
	for id: String in receipts.keys():
		if float(receipts[id])<=now: receipts.erase(id)
	if not pending.is_empty() or active.is_empty(): return
	# Recover independently of the encounter lifetime and current location.
	# One cell per batch avoids a blocked actor delaying every other cell.
	for p: Vector3i in active:
		if float(active[p])>now or not _clearance(p,false): continue
		var rows: Array[Dictionary]=[{"position":p,"remove":false}]
		var token: int=world.stream.request_temporary(rows)
		if token!=0:
			pending={"token":token,"rows":rows}
			break
