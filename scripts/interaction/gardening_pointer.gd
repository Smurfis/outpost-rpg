extends Node3D
## Explicit gardening mode, no persistent controls or extra HUD layout.
## The physical garden coordinator remains the only mutation authority.
const SELECT=preload("res://scripts/interaction/gardening_selection.gd")
const PICKER=preload("res://scripts/interaction/world_picker.gd")
const STORE=preload("res://scripts/world/voxel_section_store.gd")
const STATE=SELECT.STATE
const ACTIONS=["till","path","water","plant","plant","harvest","restore","restore"]
const ITEMS=["","","","berry_seeds","herb_seeds","","dirt","grass"]
const LABELS=["Till soil","Path","Water","Berry seeds","Herb seeds","Harvest","Fill dirt","Fill grass"]
var selection:=SELECT.new()
var game
var controls
var enabled:=false
var option:int=0
var valid:=false
var preview_receipts:Dictionary={}
var refresh_pending:=false
var submitted:=false
var confirm_requested:=false
var pending_samples:Array=[]
var release_queued:=false
var preview_elapsed:=0.0
var preview_nodes:Array[MeshInstance3D]=[]
var green:StandardMaterial3D
var red:StandardMaterial3D
var plane:PlaneMesh

func setup(owner,router)->void:
	game=owner
	controls=router
	plane=PlaneMesh.new()
	plane.size=Vector2(0.92,0.92)
	green=_material(Color(0.48,0.85,0.32,0.42))
	red=_material(Color(0.92,0.24,0.18,0.43))

func _material(c:Color)->StandardMaterial3D:
	var mat:=StandardMaterial3D.new()
	mat.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color=c
	return mat

func garden()->Variant:
	return game.get("gardening") if is_instance_valid(game) else null

func available()->bool:
	var g:Variant=garden()
	return OS.get_environment("OUTPOST_GARDENING")=="1" and is_instance_valid(g) and g._active() and g._equipped()=="hoe" and int(game.inventory.get("hoe",0))>0 and not game.hero.in_combat

func active()->bool:
	return enabled and available() and is_instance_valid(game.building) and not game.building.enabled

func moving()->bool:
	return Input.get_vector("outpost_left","outpost_right","outpost_up","outpost_down").length()>0.15 or game.hud.move_vector.length()>0.15

func select_action(index:int)->bool:
	if index<0 or index>=ACTIONS.size() or not available(): return false
	cancel()
	game.building.set_enabled(false)
	controls.cancel()
	game.clear_interaction_focus()
	game.focus_target=null
	game.hud._stop_sticky_movement()
	enabled=true
	option=index
	game.hud.toast(LABELS[option]+": select ground, then Interact to confirm.")
	return true

func exit_mode()->void:
	enabled=false
	cancel()

func cancel(keep_pointer:bool=true)->void:
	# Release may already have arrived but not yet been sampled by physics.
	# Never retain a pointer whose real release was consumed.
	selection.cancel(keep_pointer and not release_queued)
	release_queued=false
	pending_samples.clear()
	refresh_pending=false
	confirm_requested=false
	submitted=false
	valid=false
	preview_receipts.clear()
	_hide_preview()

func _hide_preview()->void:
	for node:MeshInstance3D in preview_nodes: node.hide()

func owns(id:int)->bool:
	return selection.owns(id)

## Only accepted world starts are routed here. The owning pointer is
## reserved immediately, while actual raycasts run on the physics tick.
func begin(id:int,screen:Vector2)->bool:
	if not active() or controls.modal_open() or moving() or selection.pointer!=SELECT.NONE or submitted or garden().busy() or not garden().queued.is_empty(): return false
	if not selection.begin(id,null): return false
	# begin(null) deliberately reserves an unresolved pointer, not a
	# valid cell. The first sample may unblock it once, on physics.
	selection.blocked=false
	pending_samples=[{"kind":"start","id":id,"screen":screen}]
	submitted=false
	valid=false
	preview_receipts.clear()
	_hide_preview()
	controls.cancel()
	return true

func drag(id:int,screen:Vector2,over_ui:bool)->bool:
	if not owns(id): return false
	if release_queued: return true
	if over_ui or not active() or controls.modal_open():
		cancel()
		return true
	if selection.blocked: return true
	# Coalesce motion to one final sample per physics step. Preserve start.
	if not pending_samples.is_empty() and pending_samples[-1].kind=="drag": pending_samples.pop_back()
	pending_samples.append({"kind":"drag","id":id,"screen":screen})
	return true

func release(id:int,screen:Vector2,cancelled:bool)->bool:
	if not owns(id): return false
	if release_queued: return true
	if cancelled or selection.blocked or not active() or controls.modal_open():
		cancel()
		selection.release(id,true)
		return true
	release_queued=true
	pending_samples.append({"kind":"release","id":id,"screen":screen})
	return true

## Only the real streamed top-face can start/end a selection. Do not
## select hidden cave fallback, water, entities, legacy island or LOD.
func _pick(screen:Vector2)->Variant:
	if controls.point_over_ui(screen): return null
	var hit:Dictionary=PICKER.resolve(game,screen)
	var body:Variant=hit.get("collider")
	if hit.is_empty() or hit.get("target")!=null or not is_instance_valid(body) or not body.get_meta("physical_voxel_section",false) or hit.get("cave_pick",false): return null
	if Vector3(hit.normal).y<0.9: return null
	var g:Variant=garden()
	var at:Vector3=g.world.world_position(hit.position)
	if not at.is_finite(): return null
	var p:=Vector3i(floori(at.x),floori(at.y-0.015),floori(at.z))
	if not STATE.valid_cell(p) or not g.world.contains(p.x,p.z): return null
	if not g.world.stream.is_physics_ready(STORE.section_of(p)): return null
	var expected:float=float(p.y)+(0.9 if g.world.stream.surface_shape(p)!="" else 1.0)
	if absf(at.y-expected)>0.025: return null
	return p if _column(Vector2i(p.x,p.z))==p else null

## Intermediate cells are resolved against a real floor, not a guessed
## constant Y rectangle. Reject cliffs, intervening props, and a floor
## whose owning resident is not synchronized.
func _column(q:Vector2i)->Variant:
	var g:Variant=garden()
	if not g.world.contains(q.x,q.y): return null
	var y:int=floori(g.world.surface_cell_y_at(q.x,q.y))-1
	var p:=Vector3i(q.x,y,q.y)
	if not STATE.valid_cell(p) or not g.world.stream.is_physics_ready(STORE.section_of(p)): return null
	var expected:float=float(y)+(0.9 if g.world.stream.surface_shape(p)!="" else 1.0)
	var top:Vector3=g.world.scene_position(Vector3(q.x+0.5,expected,q.y+0.5))
	if not top.is_finite(): return null
	var ray:=PhysicsRayQueryParameters3D.create(top+Vector3.UP*0.8,top-Vector3.UP*0.2,1|2|8,[game.hero.get_rid()])
	ray.collide_with_areas=true
	var hit:Dictionary=game.get_world_3d().direct_space_state.intersect_ray(ray)
	if hit.is_empty() or Vector3(hit.normal).y<0.9 or absf(float(hit.position.y)-top.y)>0.025: return null
	var body:Variant=hit.get("collider")
	if not is_instance_valid(body) or not body.get_meta("physical_voxel_section",false): return null
	var section:=STORE.section_of(p)
	var resident:Variant=g.world.stream.publisher.residents.get(STORE.section_key(section.x,section.y,section.z))
	if not is_instance_valid(resident) or body.get_parent()!=resident: return null
	return p

func _sample(job:Dictionary)->void:
	if not owns(job.id) or selection.blocked:
		if job.kind=="release":
			release_queued=false
			selection.release(job.id,true)
			refresh_pending=true
		return
	var picked:Variant=_pick(job.screen)
	if job.kind=="start":
		if not STATE.valid_cell(picked):
			selection.blocked=true
			return
		selection.first=picked
		selection.last=picked
	if selection.first==null: return
	selection.update(job.id,picked,_column)
	if job.kind=="release":
		release_queued=false
		selection.release(job.id,picked==null)
		if selection.cells.is_empty(): game.hud.toast("Choose a complete reachable garden plot.")
		else: game.hud.toast("%s: %d cells — Interact to confirm." % [LABELS[option],selection.cells.size()])
	refresh_pending=true

func _plan()->Dictionary:
	var g:Variant=garden()
	if not active() or selection.cells.is_empty() or g.busy() or not g.queued.is_empty(): return {}
	return g.state.plan(selection.cells,ACTIONS[option],ITEMS[option],game.inventory,g._equipped(),g._probe,game.equipped_bag_id(),game.equipped_bag_stars())

func _refresh_preview()->void:
	refresh_pending=false
	var plan:=_plan()
	valid=not plan.is_empty()
	preview_receipts=plan.get("receipts",{}).duplicate(true)
	_hide_preview()
	var g:Variant=garden()
	for i:int in range(selection.cells.size()):
		var p:Vector3i=selection.cells[i]
		if i>=preview_nodes.size():
			var node:=MeshInstance3D.new()
			node.mesh=plane
			node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			add_child(node)
			preview_nodes.append(node)
		var visual:=preview_nodes[i]
		var height:float=0.9 if g.world.stream.surface_shape(p)!="" else 1.0
		visual.global_position=g.world.scene_position(Vector3(p)+Vector3(0.5,height+0.025,0.5))
		visual.material_override=green if valid else red
		visual.visible=visual.global_position.is_finite()

func context()->Dictionary:
	if not active(): return {}
	var label:String=LABELS[option].to_upper()
	if selection.pointer!=SELECT.NONE: label="SELECTING"
	elif submitted or garden().busy(): label="WORKING"
	elif valid: label="CONFIRM %d"%selection.cells.size()
	elif not selection.cells.is_empty(): label="INVALID PLOT"
	else: label="SELECT PLOT"
	return {"kind":"garden","label":label,"icon":"hand"}

func confirm()->bool:
	if not enabled: return false
	if not active():
		exit_mode()
		return true
	if selection.pointer!=SELECT.NONE or submitted or confirm_requested or controls.modal_open(): return true
	if not valid:
		game.hud.toast("Select a valid garden plot first.")
		return true
	confirm_requested=true
	return true

func _session_guard(generation:int)->bool:
	return active() and selection.generation==generation and submitted and not controls.modal_open() and not moving() and not controls.rotating and controls.gesture_button==0

func _confirm_physics()->void:
	confirm_requested=false
	var plan:=_plan()
	if plan.is_empty() or plan.receipts!=preview_receipts:
		_refresh_preview()
		game.hud.toast("Garden changed; review the selection again.")
		return
	var g:Variant=garden()
	var cells:Array=selection.cells.duplicate()
	var receipts:Dictionary=preview_receipts.duplicate(true)
	submitted=true
	if not g.enqueue_pointer(cells,ACTIONS[option],ITEMS[option],receipts,_session_guard.bind(selection.generation)):
		submitted=false
		game.hud.toast("Garden busy; try again.")
		return
	selection.cells.clear()
	valid=false
	preview_receipts.clear()
	_hide_preview()

func _physics_process(delta:float)->void:
	if not is_instance_valid(game) or not is_instance_valid(controls): return
	if enabled and not active():
		exit_mode()
		return
	if not enabled: return
	if controls.modal_open() or moving() or controls.rotating or controls.gesture_button!=0:
		if selection.pointer!=SELECT.NONE or not selection.cells.is_empty() or submitted or confirm_requested: cancel()
		return
	for job:Dictionary in pending_samples:
		_sample(job)
	pending_samples.clear()
	if refresh_pending: _refresh_preview()
	# Recheck after changes in loaded terrain or inventory, but do not
	# silently replace a confirmed receipt. An explicit stale confirmation
	# must ask the player to review the selection again.
	if confirm_requested: _confirm_physics()
	preview_elapsed+=delta
	if preview_elapsed>=0.25 and not selection.cells.is_empty() and selection.pointer==SELECT.NONE:
		preview_elapsed=0.0
		var current:=_plan()
		if current.is_empty() or current.get("receipts",{})!=preview_receipts:
			valid=false
			for visual:MeshInstance3D in preview_nodes:
				if visual.visible: visual.material_override=red
	if submitted:
		var g:Variant=garden()
		if not g.busy() and g.queued.is_empty(): submitted=false
