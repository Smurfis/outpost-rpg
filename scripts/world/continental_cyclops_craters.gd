extends Node3D
## Completion-aware adaptation of the isolated impact planner to the live
## asynchronous streamer. Craters are memory-only overlays on base voxels.
const STORE=preload("res://scripts/world/voxel_section_store.gd")
const RULES=preload("res://scripts/world/goblin_temporary_terrain_impact.gd")
const MAX_ACTIVE:=16
const RECEIPT_LIFETIME:=120.0
var world
var game: Node
var allowed: Dictionary={}
var active: Dictionary={}
var receipts: Dictionary={}
var pending: Dictionary={}
var now:=0.0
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
	# Protect feet, support, body and a motion margin. Rechecked by streamer
	# just before publishing; no permanent edits while a crater is active.
	var actors: Array=get_tree().get_nodes_in_group("enemies")
	if is_instance_valid(game.hero): actors.append(game.hero)
	for body in actors:
		if not is_instance_valid(body) or not body is CharacterBody3D or not body.is_inside_tree(): continue
		var at: Vector3=body.global_position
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
	var token: int=world.stream.request_temporary(rows)
	if token==0: return false
	pending={"token":token,"rows":rows,"refresh":refresh,"recovery":recovery,"receipt":id}
	return true

func _completed(token: int,committed: bool) -> void:
	if pending.is_empty() or int(pending.token)!=token: return
	var batch:=pending
	pending={}
	if not committed:
		rejected_count+=1
		return
	for row: Dictionary in batch.rows:
		var p: Vector3i=row.position
		if row.remove:
			active[p]=now+float(batch.recovery)
			removed_count+=1
		else:
			active.erase(p)
			restored_count+=1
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
