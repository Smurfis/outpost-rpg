extends Node3D
## Experimental restored-mainland coordinator. Garden rows are the only
## persisted shape/crop metadata; stream overrides are derived from them.
## CODEX REVIEW: replace developer coordinate commands with existing
## pointer/radial controls after the real physics fixture is accepted.
const STATE=preload("res://scripts/world/gardening_state.gd")
const SHAPES=preload("res://scripts/world/gardening_stream_shapes.gd")
const STORE=SHAPES.STORE
const PLANTS=preload("res://scripts/world/gardening_plant_geometry.gd")
var state:=STATE.new()
var game:Node3D
var world:Node3D
var pending:Dictionary={}
var queued:Dictionary={}
var pointer_guard:Callable
var checkpoint_pending:=false
var invalid:=false
var clock_fraction:=0.0
var refresh_time:=0.0
var crop_nodes:Dictionary={}
var moisture_refresh:=false

func setup(owner:Node3D,mainland:Node3D)->void:
	game=owner
	world=mainland
	world.stream.garden_shapes_enabled=true
	world.stream.surface_edit_finished.connect(_finished)

func shape_rows()->Array:
	var rows:Array=[]
	for p:Vector3i in state.rows:
		var kind:=state.surface(p,"")
		if kind in SHAPES.KINDS: rows.append([p.x,p.y,p.z,kind])
	return rows

func import_state(raw:Variant)->bool:
	if not state.import_state(raw): return false
	for p:Vector3i in state.rows:
		if not world.contains(p.x,p.z) or world.underground_region(Vector3(p)) or p.y!=floori(world.surface_cell_y_at(p.x,p.z))-1 or p.y+0.9<=world.SEA: return false
	return world.stream.import_surface_shapes(shape_rows())

func busy()->bool:
	return invalid or checkpoint_pending or not pending.is_empty() or moisture_refresh

func can_save()->bool:
	return not invalid and pending.is_empty() and not moisture_refresh

func _active()->bool:
	return not invalid and is_instance_valid(game.hero) and game.hero.health>0 and not game.hero.swimming and world.active_overworld() and not world.pending_teleport.is_finite() and not world.edit_checkpoint_rejected

func _ready(section:Vector3i)->bool:
	if world.stream.is_physics_ready(section): return true
	# A staged edit leaves its exact old resident installed until the
	# single publication callback. No other transaction gains readiness.
	var key:=STORE.section_key(section.x,section.y,section.z)
	var tx:Dictionary=world.stream.staged_edit
	if tx.is_empty() or not tx.keys_set.has(key) or (not tx.get("surface",false) and tx.get("restore_support",{}).is_empty()): return false
	var resident:Variant=world.stream.publisher.residents.get(key)
	return is_instance_valid(resident) and resident.is_inside_tree() and not resident.is_queued_for_deletion() and Engine.get_physics_frames()>int(world.stream.published_frames.get(key,Engine.get_physics_frames()))

func _water_near(p:Vector3i)->bool:
	# Provisional watering policy: reachable actual open-ocean source,
	# not a fabricated moisture item or rain simulation.
	var store:STORE=world.stream.streamer.world.voxels
	for d:Vector3i in [Vector3i.LEFT,Vector3i.RIGHT,Vector3i.FORWARD,Vector3i.BACK]:
		for distance:int in range(1,5):
			var q:=Vector3i(p.x+d.x*distance,-3,p.z+d.z*distance)
			if not world.contains(q.x,q.z) or world.surface_cell_y_at(q.x,q.z)>world.SEA: continue
			if _ready(STORE.section_of(q)) and _ready(STORE.section_of(q+Vector3i.UP)) and store.voxel_at(q)==0 and store.voxel_at(q+Vector3i.UP)==0: return true
	return false

func _probe(p:Vector3i,action:String)->Dictionary:
	if not _active() or not SHAPES.valid_cell(p) or not world.contains(p.x,p.z) or world.underground_region(Vector3(p)) or p.y+0.9<=world.SEA: return {}
	if p.y!=floori(world.surface_cell_y_at(p.x,p.z))-1: return {}
	if not is_instance_valid(game.building) or game.building._castle_protected(p) or game.building.blocks.has(p) or game.building.blocks.has(p+Vector3i.UP): return {}
	if is_instance_valid(world.trails) and world.trails.is_road(p.x,p.z): return {}
	var at:Vector3=world.scene_position(Vector3(p)+Vector3(0.5,1.0,0.5))
	if not at.is_finite() or at.distance_to(game.hero.global_position+Vector3.UP*0.8)>game.building.MAX_REACH: return {}
	if not is_instance_valid(world.craters) or not world.craters._clearance(p,true) or not game.prop_placement.available(Vector3(p)+Vector3.ONE*0.5,0.4): return {}
	var section:=STORE.section_of(p)
	var key:=STORE.section_key(section.x,section.y,section.z)
	var store:STORE=world.stream.streamer.world.voxels
	for q:Vector3i in STATE.halo([p]).values():
		if not _ready(q): return {}
	if store.voxel_at(p) not in [1,2] or store.voxel_at(p+Vector3i.UP)!=0 or store.voxel_at(p+Vector3i.DOWN)==0: return {}
	# Occupied props/areas in the air above the target may not be buried.
	var box:=BoxShape3D.new()
	box.size=Vector3(0.94,0.88,0.94)
	var query:=PhysicsShapeQueryParameters3D.new()
	query.shape=box
	query.transform=Transform3D(Basis.IDENTITY,at+Vector3.UP*0.5)
	query.collision_mask=1|2|8
	query.collide_with_areas=true
	if not game.get_world_3d().direct_space_state.intersect_shape(query,1).is_empty(): return {}
	var shape:String=world.stream.surface_shape(p)
	var material:="grass" if store.voxel_at(p)==1 else "dirt"
	var kind:=state.surface(p,material)
	if (kind in SHAPES.KINDS)!=(shape in SHAPES.KINDS) or (kind=="path")!=(shape=="path"): return {}
	# Moisture appearance may lag until the next actor-safe repaint;
	# the collision height and persisted growth state never diverge.
	var resident:Node=world.stream.publisher.residents[key]
	return {"ready":true,"allowed":true,"above_clear":true,"dry_land":true,"material":material,"surface":kind,"revision":int(world.stream.published_frames[key]),"resident":resident.get_instance_id(),"water_available":_water_near(p) if action in ["till","water"] else false}

func _equipped()->String:
	return str(game.equipment.get("tool_gardening","")) if game.active_quick_tool=="hoe" else ""

func _validate()->bool:
	return not pending.is_empty() and (not pointer_guard.is_valid() or pointer_guard.call()) and state.validate_plan(pending,game.inventory,_equipped(),_probe,game.equipped_bag_id(),game.equipped_bag_stars())

func _guard(_p:Vector3i,_kind:String)->bool:
	return _validate()

func enqueue_pointer(cells:Array,action:String,item:String,receipts:Dictionary,guard:Callable)->bool:
	if busy() or not queued.is_empty() or not guard.is_valid() or not guard.call(): return false
	queued={"cells":cells.duplicate(),"action":action,"item":item,"receipts":receipts.duplicate(true),"guard":guard}
	return true

func request(cells:Array,action:String,item:String,expected_receipts:Dictionary={},session:Callable=Callable())->bool:
	if busy() or not _active() or not world.stream.staged_edit.is_empty() or not world.stream.owner_handoff.is_empty() or not game.building.pending_terrain.is_empty(): return false
	if session.is_valid() and not session.call(): return false
	pending=state.plan(cells,action,item,game.inventory,_equipped(),_probe,game.equipped_bag_id(),game.equipped_bag_stars())
	if pending.is_empty(): return false
	if session.is_valid() and pending.receipts!=expected_receipts:
		pending={}
		return false
	pointer_guard=session
	var changes:Array=[]
	for p:Vector3i in pending.changes:
		var row:Dictionary=pending.changes[p]
		var kind:String=row.kind
		if kind=="soil": kind="soil_moist" if state.clock<int(row.moist_until) else "soil_dry"
		if kind=="grass": kind=""
		if world.stream.surface_shape(p)!=kind: changes.append({"position":p,"shape":kind})
	if changes.is_empty():
		if not _validate():
			pending={}
			pointer_guard=Callable()
			return false
		_finished(true)
		return true
	if not world.stream.request_surface_edits(changes,_guard):
		pending={}
		pointer_guard=Callable()
		return false
	return true

func _finished(committed:bool)->void:
	if moisture_refresh:
		moisture_refresh=false
		return
	if pending.is_empty(): return
	var receipt:=pending
	pending={}
	pointer_guard=Callable()
	if not committed:
		game.hud.toast("Garden edit cancelled; no items spent.")
		return
	if not state.accept_published(receipt):
		invalid=true
		world.edit_checkpoint_rejected=true
		push_error("Garden publication receipt invalid; checkpoint preserved.")
		return
	for item:String in receipt.inventory_delta:
		game.inventory[item]=int(game.inventory.get(item,0))+int(receipt.inventory_delta[item])
	checkpoint_pending=not game._save()
	game._refresh_menu()
	game.hud.toast("Garden updated." if not checkpoint_pending else "Garden updated; checkpoint retry pending.")

## Existing block placement performs one material+shape transaction.
## Refuse crops instead of silently deleting seeds or producing loot.
func conflicts(at:Vector3,radius:float)->bool:
	# CODEX REVIEW: index by section if the bounded 4096-row scan becomes
	# measurable. Use logical coordinates and the original prop margin.
	for p:Vector3i in state.rows:
		if state.rows[p].kind=="grass": continue
		var distance:=Vector2(at.x-p.x-0.5,at.z-p.z-0.5).length()
		if distance<radius+0.71+0.3: return true
	return false

func can_cover(p:Vector3i)->bool:
	if busy() or not state.rows.has(p) or state.rows[p].crop!="" or state.surface(p,"") not in SHAPES.KINDS: return false
	return not _probe(p,"cover").is_empty()

func cover_committed(p:Vector3i)->bool:
	if not state.rows.has(p) or state.rows[p].crop!="" or world.stream.surface_shape(p)!="": return false
	state.rows.erase(p)
	state.revision+=1
	return true

## Developer command queues work on the physics boundary. Coordinates
## use logical surface cells, not scene-space or raw camera pixels.
func command(words:PackedStringArray)->String:
	if words.size()==2 and words[1]=="status": return "Garden: %d plots | active clock %ds | pending %s" % [state.rows.size(),state.clock,str(busy())]
	if OS.get_environment("OUTPOST_GARDENING")!="1": return "Experimental gardening actions disabled."
	if busy() or not queued.is_empty(): return "Garden transaction busy."
	if words.size()<2 or words[1] not in ["till","path","water","plant","harvest","restore"]: return "Usage: .garden till|path|water|harvest X Y Z [X2 Z2]; .garden plant|restore ITEM X Y Z [X2 Z2]"
	var action:String=words[1]
	var index:=3 if action in ["plant","restore"] else 2
	if words.size() not in [index+3,index+5]: return "Use logical integer ground coordinates."
	var item:String=words[2] if index==3 else ""
	var values:Array[int]=[]
	for i:int in range(index,words.size()):
		if not words[i].is_valid_int() or absi(words[i].to_int())>=65536: return "Invalid ground coordinates."
		values.append(words[i].to_int())
	var a:=Vector2i(values[0],values[2])
	var b:=Vector2i(values[3],values[4]) if values.size()==5 else a
	var y:int=values[1]
	var cells:=STATE.drag(a,b,func(q:Vector2i)->Vector3i: return Vector3i(q.x,y,q.y))
	if cells.is_empty(): return "Garden selection exceeds 16 cells."
	queued={"cells":cells,"action":action,"item":item}
	return "Garden request queued for guarded physics publication."

func _repaint_guard(p:Vector3i,kind:String)->bool:
	return state.rows.has(p) and state.surface(p,"")==kind and not _probe(p,"repaint").is_empty()

func _refresh_moisture()->void:
	if busy() or not world.stream.staged_edit.is_empty(): return
	for p:Vector3i in state.rows:
		var desired:=state.surface(p,"")
		if desired not in ["soil_dry","soil_moist"] or world.stream.surface_shape(p)==desired or _probe(p,"repaint").is_empty(): continue
		moisture_refresh=true
		if not world.stream.request_surface_edits([{"position":p,"shape":desired}],_repaint_guard): moisture_refresh=false
		break

## CODEX REVIEW: bounded visible-only nodes are a first integration.
## Batch by mesh/section into MultiMesh if plots become dense. Nodes
## never own crop growth or collision; original terrain remains solid.
func _refresh_crops()->void:
	var desired:Dictionary={}
	if world.active_overworld():
		for p:Vector3i in state.rows:
			var stage:=state.stage(p)
			if stage==0 or not world.stream.is_physics_ready(STORE.section_of(p)): continue
			var crop:String=state.rows[p].crop
			var mesh:=PLANTS.build(crop,stage,world.stream.journal_seed,p)
			if mesh!=null: desired[p]=mesh
	for p:Vector3i in crop_nodes.keys():
		if not desired.has(p):
			crop_nodes[p].queue_free()
			crop_nodes.erase(p)
	for p:Vector3i in desired:
		if not crop_nodes.has(p):
			var node:=MeshInstance3D.new()
			node.position=Vector3(p)+Vector3(0.5,0.9,0.5)
			add_child(node)
			crop_nodes[p]=node
		if crop_nodes[p].mesh!=desired[p]: crop_nodes[p].mesh=desired[p]

func _physics_process(delta:float)->void:
	if not is_instance_valid(world) or invalid: return
	if checkpoint_pending:
		refresh_time+=delta
		if refresh_time>=1.0:
			refresh_time=0.0
			checkpoint_pending=not game._save()
		return
	if not queued.is_empty() and not busy():
		var job:=queued
		queued={}
		if not request(job.cells,job.action,job.item,job.get("receipts",{}),job.get("guard",Callable())): game.hud.toast("Garden request refused: check ground, reach, tools and materials.")
	if not busy() and _active():
		clock_fraction+=delta
		if clock_fraction>=1.0:
			clock_fraction-=1.0
			state.advance(1)
	refresh_time+=delta
	if refresh_time>=0.5:
		refresh_time=0.0
		if not busy(): _refresh_moisture()
		_refresh_crops()
