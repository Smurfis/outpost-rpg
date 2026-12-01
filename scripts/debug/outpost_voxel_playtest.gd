extends "res://scripts/debug/voxel_tools_lab.gd"
## Opt-in gameplay bridge: original Outpost adventurer art, native voxel
## collision and editing. Does not start legacy RPG systems or touch their saves.
const ART = preload("res://scripts/voxel/voxel_character.gd")
const MINING = preload("res://scripts/world/voxel_block_mining.gd")
const CRACK_MESH = preload("res://scripts/world/voxel_crack_mesh.gd")
var crack_nodes := {}
var crack_meshes := {}
var crack_material: StandardMaterial3D
var crack_elapsed := 0.0
const CATALOG = preload("res://scripts/world/voxel_block_catalog.gd")
# Temporary starter tools for this isolated scene; real equipment is not yet connected.
const DEMO_TOOL_POWERS := {"pickaxe": 2.0, "axe": 2.0}
const QUERY = preload("res://scripts/world/voxel_terrain_query.gd")
const LEDGER = preload("res://scripts/world/voxel_edit_ledger.gd")
const PROPS = preload("res://scripts/voxel/voxel_props.gd")
const BUILD_TARGET = preload("res://scripts/world/voxel_build_target.gd")
const STEP_DUST = preload("res://scripts/vfx/step_dust.gd")
const GRAVITY = preload("res://scripts/world/voxel_gravity.gd")
const ORE_PICKUP = preload("res://scripts/world/voxel_ore_pickup.gd")
const MAX_LIVE_ORE := 24
var ore_bodies := {}
var ore_scan: Array = []
var ore_cursor := 0
var ore_elapsed := 0.0
var recent_ore := {}
var gravity_scan: Array = []
var gravity_index := 0
var gravity_elapsed := 0.0
var build_form := "cube"
var build_rotation := 0
var preview_model := -1
var preview_meshes := {}
var hop_state := ""
var hop_cell := Vector3i.ZERO
var hop_material := 0
var hop_elapsed := 0.0
var hop_speed := 7.0
# Fixed independent anchors, not an order-dependent search across chunks.
const CAMP_SITES := [
	{"id": "tent", "origin": Vector2i(-9, 4), "size": Vector2i(4, 4), "clearance": 2},
	{"id": "crate_a", "origin": Vector2i(5, 4), "size": Vector2i(2, 2), "clearance": 1},
	{"id": "crate_b", "origin": Vector2i(-5, -6), "size": Vector2i(2, 2), "clearance": 1}]
var camp_resolved := {}
var camp_protected: Array[AABB] = []
var camp_elapsed := 0.0
var ledger = LEDGER.new()
var recovering_edit := false
var recovery_elapsed := 0.0
var equipped_tools := {"tool_wood": "axe", "tool_mining": "pickaxe"}
var tool_inventory := {"axe": 1, "pickaxe": 1}
var terrain_query
var mining = MINING.new()
var mining_armed := false
var rig: Node3D
var limbs: Array[Node3D] = []
var walk_phase := 0.0
var smart_tool := true
var held_tool := ""
var hand_grip: Node3D
var held_visual: MeshInstance3D
var held_visual_key := ""
var mining_phase := 0.0
var preview: MeshInstance3D
var preview_material: StandardMaterial3D
var preview_elapsed := 0.0
var preview_solid:MeshInstance3D
var preview_fill:StandardMaterial3D
var preview_solid_meshes:Dictionary={}
var editable_label_clock:=0.0

func _database_filename() -> String:
	return "outpost_playtest_seed64012_v2.sqlite"

func _journal_folder() -> String:
	return "user://voxel_tools_lab/inventory_v2"

func _ready() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--voxel-lab-"):
			_make_hud()
			_fail("Use voxel_tools_lab.tscn for the original sentinel test")
			return
	var folder := "user://voxel_tools_lab"
	var existing := FileAccess.file_exists(folder.path_join(_database_filename()))
	if not ledger.open(_journal_folder(), not existing):
		_make_hud()
		_fail("Inventory journal: " + ledger.error)
		return
	var pending_terrain: bool = not ledger.pending.is_empty() and ledger.pending.get("kind","edit") in ["edit","fall","ore_drop","tree_fell","creator_edit"]
	if not existing and (ledger.has_terrain_edits or pending_terrain):
		_make_hud()
		_fail("Terrain database missing for existing inventory journal; refusing to regenerate")
		return
	if ledger.pending.get("kind", "") in ["collect", "prop_fell", "rpg_craft", "rpg_equip", "rpg_discard", "rpg_kill", "rpg_claim", "rpg_plant", "rpg_mastery", "rpg_position", "rpg_death", "rpg_grave_take", "rpg_map", "rpg_quick", "rpg_consume", "rpg_starter_quest"] and not ledger.finish():
		_make_hud()
		_fail("Cannot recover journal-only transaction: " + ledger.error)
		return
	super._ready()
	if failed:
		return
	if not ledger.pending.is_empty():
		recovering_edit = true
		var recovery_center := Vector3(ledger.pending.cell) + Vector3.ONE * 0.5
		if ledger.pending.get("kind", "") == "fall":
			recovery_center = recovery_center.lerp(Vector3(ledger.pending.destination) + Vector3.ONE * 0.5, 0.5)
		viewer.global_position = recovery_center
		notice = "Recovering interrupted terrain edit"


func _make_world() -> void:
	super._make_world()
	terrain_query = QUERY.new(tool)

func _make_player() -> void:
	super._make_player()
	for child in player.get_children():
		if child is MeshInstance3D:
			child.hide()
	rig = Node3D.new()
	rig.name = "OutpostAdventurerVisual"
	rig.position.y = -0.75
	rig.scale = Vector3.ONE * 0.62
	player.add_child(rig)
	_add_art("adventurer_torso", rig, Vector3.ZERO)
	var head := _add_art("adventurer_head", rig, Vector3(0, 1.89, -0.035))
	if head != null:
		head.scale = Vector3.ONE * 1.18
	for i in range(4):
		var pivot := Node3D.new()
		pivot.position = [Vector3(-0.54, 1.51, 0.02), Vector3(0.54, 1.51, 0.02), Vector3(-0.205, 0.78, 0), Vector3(0.205, 0.78, 0)][i]
		rig.add_child(pivot)
		limbs.append(pivot)
		_add_art("adventurer_arm" if i < 2 else "adventurer_leg", pivot, Vector3.ZERO)
	hand_grip = Node3D.new()
	hand_grip.position = Vector3(0.03, -0.60, -0.11)
	limbs[1].add_child(hand_grip)
	_show_held("")
	_make_preview()

func _add_art(id: String, parent: Node3D, at: Vector3) -> MeshInstance3D:
	var part := ART.create_part(id)
	if part != null:
		part.position = at
		parent.add_child(part)
	return part

func _show_held(tool_id: String) -> void:
	var key := tool_id if not tool_id.is_empty() else "block_%d" % selected
	if key == held_visual_key:
		return
	held_visual_key = key
	if is_instance_valid(held_visual):
		hand_grip.remove_child(held_visual)
		held_visual.queue_free()
	if tool_id == "hand":
		held_visual = null
		return
	if tool_id.is_empty():
		held_visual = MeshInstance3D.new()
		if CATALOG.shape(selected) == "cube":
			var cube := BoxMesh.new()
			cube.size = Vector3.ONE * 0.36
			held_visual.mesh = cube
		else:
			held_visual.mesh = SHAPE_MESH.make_mesh(selected)
			held_visual.scale = Vector3.ONE * 0.36
			held_visual.position = -Vector3.ONE * 0.18
		var material := StandardMaterial3D.new()
		material.albedo_color = CATALOG.tint(selected)
		held_visual.material_override = material
		hand_grip.add_child(held_visual)
	else:
		held_visual = _add_art("hand_" + tool_id, hand_grip, Vector3.ZERO)
		if held_visual != null:
			held_visual.scale = Vector3.ONE * 0.64
			held_visual.rotation = Vector3(PI + 0.52, -0.08, 0.19)

func _make_preview() -> void:
	preview = MeshInstance3D.new()
	var mesh := ImmediateMesh.new()
	mesh.surface_begin(Mesh.PRIMITIVE_LINES)
	var corners: Array[Vector3] = [
		Vector3(0,0,0), Vector3(1,0,0), Vector3(1,0,1), Vector3(0,0,1),
		Vector3(0,1,0), Vector3(1,1,0), Vector3(1,1,1), Vector3(0,1,1)]
	for edge in [Vector2i(0,1), Vector2i(1,2), Vector2i(2,3), Vector2i(3,0),
		Vector2i(4,5), Vector2i(5,6), Vector2i(6,7), Vector2i(7,4),
		Vector2i(0,4), Vector2i(1,5), Vector2i(2,6), Vector2i(3,7)]:
		for index in [edge.x, edge.y]:
			mesh.surface_add_vertex((corners[index] - Vector3.ONE * 0.5) * 1.008 + Vector3.ONE * 0.5)
	mesh.surface_end()
	preview.mesh = mesh
	preview_material = StandardMaterial3D.new()
	preview_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	preview.material_override = preview_material
	preview.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(preview)
	preview_solid=MeshInstance3D.new()
	preview_fill=StandardMaterial3D.new()
	preview_fill.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
	preview_fill.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
	preview_fill.cull_mode=BaseMaterial3D.CULL_DISABLED
	preview_solid.material_override=preview_fill
	preview_solid.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	preview_solid.position=Vector3.ONE*-0.005
	preview_solid.scale=Vector3.ONE*1.01
	preview.add_child(preview_solid)
	preview.hide()

func _target(screen: Vector2):
	var origin := _world_ray_origin(screen)
	var direction := camera.project_ray_normal(screen).normalized()
	var travelled := 0.0
	# Native raycast supplies full-cell candidates. Refine non-cube hits
	# against the actual model, skipping empty portions of partial voxels.
	for _i in range(24):
		var remaining := camera.far - travelled
		if remaining <= 0.0:
			break
		var start := origin + direction * travelled
		var hit = tool.raycast(start, direction, remaining)
		if hit == null:
			return null
		var cell: Vector3i = hit.position
		var sample: Dictionary = terrain_query.sample_cell(cell)
		if sample.status != "loaded":
			return null
		if CATALOG.shape(sample.id) == "cube":
			return {"position": cell, "previous_position": hit.previous_position}
		var exact := SHAPE_MESH.intersect(sample.id, cell, start, direction, remaining)
		if not exact.is_empty():
			return exact
		var skip := SHAPE_MESH.exit_distance(cell, start, direction)
		if not is_finite(skip) or skip < 0.0:
			return null
		travelled += skip + 0.001
	return null

# Standing on a native cube, not on a camp collider or in mid-air.
func _standing_support() -> Dictionary:
	if not player.is_on_floor():
		return {}
	var feet := BUILD_TARGET.feet_cell(player.global_position)
	var support: Vector3i = feet + Vector3i.DOWN
	var sample: Dictionary = terrain_query.sample_cell(support)
	if sample.status != "loaded" or not sample.full_support:
		return {}
	if absf(player.global_position.y - 0.75 - float(feet.y)) > 0.12:
		return {}
	return {"feet": feet, "support": support, "id": sample.id}

func _build_target(screen: Vector2) -> Dictionary:
	var hit = _target(screen)
	var standing := _standing_support()
	if not standing.is_empty():
		var origin := _world_ray_origin(screen)
		var direction := camera.project_ray_normal(screen)
		var bridge := BUILD_TARGET.bridge_cell(origin, direction, standing.support, camera.far)
		if not bridge.is_empty() and _placement_error(bridge.cell, selected).is_empty():
			# Only extend the top edge into air. A nearer visible voxel wins.
			if hit == null or (hit.position.y < int(standing.support.y) or hit.previous_position == bridge.cell):
				return {"cell": bridge.cell, "kind": "bridge"}
		if hit != null and hit.position == standing.support and hit.previous_position == standing.feet:
			return {"cell": standing.feet, "kind": "hop"}
	if hit != null:
		return {"cell": hit.previous_position, "kind": "normal"}
	return {}

func _hop_error(cell: Vector3i, id: int) -> String:
	var standing := _standing_support()
	if standing.is_empty() or standing.feet != cell:
		return "Stand on a solid voxel first"
	if _camp_occupies(cell):
		return "Camp footprint protected"
	if not CATALOG.full_support(id):
		return "Hop building currently requires a full cube"
	if not _editable(cell) or tool.get_voxel(cell) != AIR:
		return "Underfoot cell unavailable"
	var denial: String = ledger.rejection(AIR, id)
	if not denial.is_empty():
		return denial
	var rise := float(cell.y + 1) + 0.78 - player.global_position.y
	if rise <= 0.0 or rise > 1.2:
		return "Cannot hop to this block"
	# Swept collision test against the actual body, including overhead props.
	if player.test_move(player.global_transform, Vector3.UP * rise):
		return "Not enough headroom"
	return ""

func _start_hop(cell: Vector3i, id: int) -> void:
	var reason := _hop_error(cell, id)
	if not reason.is_empty():
		notice = reason
		return
	hop_cell = cell
	hop_material = id
	hop_elapsed = 0.0
	hop_speed = 7.0
	hop_state = "rise"
	player.velocity = Vector3.ZERO
	notice = "Hop build"

func _abort_hop(reason: String) -> void:
	hop_state = ""
	player.velocity = Vector3.ZERO
	notice = reason

func _tick_hop(delta: float) -> void:
	if failed or quitting:
		hop_state = ""
		return
	if saving:
		return
	hop_elapsed += delta
	if hop_state == "rise":
		var required_y := float(hop_cell.y + 1) + 0.78
		var remaining := required_y - player.global_position.y
		if remaining > 0.001:
			var motion := Vector3.UP * minf(remaining, maxf(0.0, hop_speed * delta))
			hop_speed -= 18.0 * delta
			if hop_speed <= 0.0 or player.move_and_collide(motion) != null:
				_abort_hop("Hop blocked")
				return
		if player.global_position.y >= required_y - 0.001:
			# Do not write until the actual capsule has cleared the target cell.
			if not _place(hop_cell, hop_material):
				_abort_hop(notice)
				return
			hop_state = "collision"
			hop_elapsed = 0.0
			notice = "Waiting for new block collision"
		elif hop_elapsed > 1.0:
			_abort_hop("Hop timed out")
	elif hop_state == "collision":
		# Voxel mesh/collider publication is asynchronous. Hold the clear
		# capsule until physics can see the new block top, then let gravity land.
		var from := player.global_position - Vector3.UP * 0.70
		var query := PhysicsRayQueryParameters3D.create(from, from - Vector3.UP * 1.3)
		query.exclude = [player.get_rid()]
		var hit := get_world_3d().direct_space_state.intersect_ray(query)
		if not hit.is_empty() and absf(hit.position.y - float(hop_cell.y + 1)) < 0.08 and _editable(hop_cell) and tool.get_voxel(hop_cell) == hop_material:
			var tile := 4 if CATALOG.material_id(hop_material) == STONE else 11 if CATALOG.material_id(hop_material) == WOOD else 16 if hop_material == CATALOG.SAND else 3
			STEP_DUST.puff(self, hit.position + Vector3.UP * 0.04, Vector3.ZERO, tile)
			_abort_hop("Built beneath player")
		elif hop_elapsed > 8.0:
			# Never drop the player through a block whose collision is late.
			_fail("Hop block saved but collision did not arrive; reopen world")
			hop_state = ""

func _shape_preview(id: int) -> void:
	if id == preview_model:
		return
	preview_model = id
	if not preview_meshes.has(id):
		var wire := ImmediateMesh.new()
		wire.surface_begin(Mesh.PRIMITIVE_LINES)
		var triangles := SHAPE_MESH.triangles(id)
		for i in range(0, triangles.size(), 3):
			for edge in [Vector2i(0,1), Vector2i(1,2), Vector2i(2,0)]:
				for index in [edge.x, edge.y]:
					wire.surface_add_vertex((triangles[i + index] - Vector3.ONE * 0.5) * 1.008 + Vector3.ONE * 0.5)
		wire.surface_end()
		preview_meshes[id] = wire
	preview.mesh = preview_meshes[id]
	if not preview_solid_meshes.has(id):
		preview_solid_meshes[id]=SHAPE_MESH.make_mesh(id)
	preview_solid.mesh=preview_solid_meshes[id]

func _update_preview() -> void:
	if not active or failed or saving or quitting or not hop_state.is_empty() or not test_mode.is_empty():
		preview.hide()
		return
	var cell: Vector3i
	var valid := false
	var breaking:=_preview_break_mode()
	if breaking:
		var hit = _target(_aim_screen())
		if hit == null:
			preview.hide()
			return
		cell = hit.position
		if _in_reach(cell) and _editable(cell) and not _camp_occupies(cell):
			valid = ledger.rejection(tool.get_voxel(cell), AIR).is_empty()
	else:
		var target := _build_target(_aim_screen())
		if target.is_empty():
			preview.hide()
			return
		cell = target.cell
		valid = _hop_error(cell, selected).is_empty() if target.kind == "hop" else _placement_error(cell, selected).is_empty()
	preview.position = Vector3(cell)
	var model: int = tool.get_voxel(cell) if breaking else selected
	if not CATALOG.is_placeable(model):
		preview.hide()
		return
	_shape_preview(model)
	preview_material.albedo_color = Color("#ffe5a0") if breaking and valid else Color("#78d5ff") if valid else Color("#f47777")
	preview_fill.albedo_color=Color(0.22,0.65,1.0,0.22) if valid else Color(1.0,0.18,0.22,0.23)
	preview_solid.visible=not breaking
	preview.show()

func _process(delta: float) -> void:
	mining.tick(delta)
	crack_elapsed += delta
	if crack_elapsed >= 0.10 and is_instance_valid(player) and not failed:
		crack_elapsed = 0.0
		_update_cracks()
	# Finish the inventory commit BEFORE the base scene announces save success
	# or exits. During recovery, the viewer is pinned to the pending cell.
	if saving and not ledger.pending.is_empty() and save_tracker.is_complete() and not save_tracker.is_aborted():
		var committed: Dictionary = ledger.pending.duplicate()
		if not ledger.finish():
			saving = false
			quitting = false
			_fail("Terrain saved; inventory commit pending: " + ledger.error)
			return
		_on_edit_committed(committed, recovering_edit)
		if committed.get("kind", "") == "ore_drop" and not recovering_edit:
			recent_ore[int(committed.seq)] = true
		if recovering_edit:
			recovering_edit = false
			viewer.position = Vector3.ZERO
			elapsed = 0.0
	super._process(delta)
	if not is_instance_valid(player) or not is_instance_valid(label):
		return
	editable_label_clock+=delta
	if label.visible and editable_label_clock>=0.25:
		editable_label_clock=0.0
		label.text = "OUTPOST | EDITABLE WORLD | %s | %d FPS\nWASD move | Space jump | Hold LMB mine | RMB place / bridge | Ctrl+RMB hop | Shift edge guard | 1-5 material | V shape | R rotate | B smart tool | F5 save | Esc save & quit\nMain hand: %s | Selected block: %s | Rotation: %d | Smart tool: %s\nStone: %d/%d | Wood: %d/%d | Sand: %d | Dirt: %d | Leaves: %d\nOre: coal %d | iron %d | copper %d | walk near to collect\nPosition: %s\n%s" % [
			RenderingServer.get_current_rendering_method(), Engine.get_frames_per_second(),
			"Hand" if held_visual_key == "hand" else held_tool.capitalize() if not held_tool.is_empty() else CATALOG.display_name(selected),
			CATALOG.display_name(selected), CATALOG.orientation(selected) * 90, "ON" if smart_tool else "OFF",
			ledger.count(STONE), LEDGER.STACK_LIMIT, ledger.count(WOOD), LEDGER.STACK_LIMIT, ledger.count(CATALOG.SAND), ledger.count(CATALOG.DIRT), ledger.count(CATALOG.LEAVES), ledger.count(CATALOG.COAL_ORE), ledger.count(CATALOG.IRON_ORE), ledger.count(CATALOG.COPPER_ORE), str(player.global_position.snapped(Vector3(0.1, 0.1, 0.1))), notice]
	preview_elapsed += delta
	if preview_elapsed >= 0.1 and is_instance_valid(preview):
		preview_elapsed = 0.0
		_update_preview()

func _refresh_selection() -> void:
	selected = CATALOG.model_id(CATALOG.material_id(selected), build_form, build_rotation)
	_cancel_mining()
	notice = "Selected " + CATALOG.display_name(selected)

func _cancel_mining() -> void:
	mining_armed = false
	mining.reset()
	held_tool = ""
	_show_held("")
	if notice.begins_with("Mining "):
		notice = "Mining paused — cracks retained"

func _unhandled_input(event: InputEvent) -> void:
	if not active or failed or saving or quitting or not hop_state.is_empty() or not test_mode.is_empty():
		return
	if event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_LEFT:
			if event.pressed:
				mining_armed = true
			else:
				_cancel_mining()
			return
		if event.button_index == MOUSE_BUTTON_RIGHT and event.pressed:
			_cancel_mining()
			var target := _build_target(event.position)
			if event.ctrl_pressed:
				var standing := _standing_support()
				if standing.is_empty():
					notice = "Stand on a solid voxel first"
					return
				_start_hop(standing.feet, selected)
				return
			if target.is_empty():
				notice = "No voxel targeted"
			elif target.kind == "hop":
				_start_hop(target.cell, selected)
			else:
				_place(target.cell, selected)
			return
	if event is InputEventKey and event.pressed and not event.echo:
		match event.physical_keycode:
			KEY_B:
				_cancel_mining()
				smart_tool = not smart_tool
				notice = "Smart tool enabled" if smart_tool else "Smart tool disabled: hand mining"
			KEY_1, KEY_2, KEY_3, KEY_4:
				selected = CATALOG.IDS[event.physical_keycode - KEY_1]
				if selected not in [STONE, WOOD]:
					build_form = "cube"
				_refresh_selection()
			KEY_5:
				selected = CATALOG.LEAVES
				build_form = "cube"
				_refresh_selection()
			KEY_V:
				if CATALOG.material_id(selected) not in [STONE, WOOD]:
					notice = "Only stone and wood have shape variants"
				else:
					build_form = "ramp" if build_form == "cube" else "slab" if build_form == "ramp" else "cube"
					_refresh_selection()
			KEY_R:
				if build_form == "ramp":
					build_rotation = posmod(build_rotation + 1, 4)
					_refresh_selection()
			KEY_F5:
				_cancel_mining()
				_save(false)
			KEY_ESCAPE:
				_cancel_mining()
				_save(true)
			KEY_SPACE:
				var now := Time.get_ticks_msec()
				if not player.is_on_floor() and now - last_jump < 450:
					_cancel_mining()
					var cell := Vector3i((player.global_position - Vector3.UP * 1.15).floor())
					_place(cell, selected)
					last_jump = -10000
				elif player.is_on_floor():
					player.velocity.y = 7.0
					last_jump = now

func _physics_process(delta: float) -> void:
	if recovering_edit:
		if not failed and not saving:
			_recover_edit(delta)
		return
	if not hop_state.is_empty():
		_tick_hop(delta)
		return
	super._physics_process(delta)
	if not active or failed or saving or quitting or not test_mode.is_empty():
		return
	_update_camp(delta)
	_tick_ore(delta)
	if failed:
		return
	_tick_gravity(delta)
	if saving or failed:
		return
	_animate_adventurer(delta)
	if not mining_armed or not _mining_input_held() or not get_window().has_focus():
		if mining_armed or not held_tool.is_empty() or held_visual_key == "hand":
			_cancel_mining()
		return
	_mine(delta)

func _animate_adventurer(delta: float) -> void:
	var motion := Vector3(player.velocity.x, 0, player.velocity.z)
	var walking := motion.length() > 0.1 and player.is_on_floor()
	if motion.length() > 0.1:
		rig.rotation.y = lerp_angle(rig.rotation.y, atan2(-motion.x, -motion.z), minf(1.0, delta * 12.0))
	walk_phase += delta * 11.0 if walking else 0.0
	var swing := sin(walk_phase) * 0.55 if walking else 0.0
	for i in range(limbs.size()):
		var target := swing if i == 0 or i == 3 else -swing
		limbs[i].rotation.x = lerpf(limbs[i].rotation.x, target, minf(1.0, delta * 14.0))

func _mine(delta: float) -> void:
	var mouse := _aim_screen()
	var hit = _target(mouse)
	if hit == null:
		mining.reset()
		held_tool = ""
		_show_held("")
		notice = "No voxel targeted"
		return
	var cell: Vector3i = hit.position
	var sample: Dictionary = terrain_query.sample_cell(cell)
	if not _in_reach(cell) or sample.status != "loaded":
		mining.reset()
		held_tool = ""
		_show_held("")
		notice = "Mining target out of reach or not loaded"
		return
	var id: int = sample.id
	if MINING.hardness(id) <= 0.0:
		mining.reset()
		held_tool = ""
		_show_held("")
		notice = "Block cannot be mined"
		return
	if _camp_occupies(cell):
		mining.reset()
		notice = "Camp foundation protected"
		return
	var denial: String = ledger.rejection(id, AIR)
	if denial.is_empty():
		denial = _gather_denial(id)
	if not denial.is_empty():
		mining.reset()
		notice = denial
		return
	var available := CATALOG.available_tools(equipped_tools, tool_inventory, DEMO_TOOL_POWERS)
	held_tool = CATALOG.choose_tool(id, smart_tool, available)
	_show_held(held_tool if not held_tool.is_empty() else "hand")
	var progress: float = mining.advance(cell, id, CATALOG.power(id, held_tool, available), delta)
	notice = "Mining %s: %d%%" % [CATALOG.display_name(id), floori(progress * 100.0)]
	mining_phase += delta * 13.0
	limbs[1].rotation.x = -0.95 + sin(mining_phase) * 0.9
	var facing := Vector3(cell) + Vector3.ONE * 0.5 - player.global_position
	facing.y = 0.0
	if facing.length_squared() > 0.01:
		rig.rotation.y = lerp_angle(rig.rotation.y, atan2(-facing.x, -facing.z), minf(1.0, delta * 15.0))
	if progress >= 1.0:
		# Recheck immediately before changing the authoritative voxel.
		if _editable(cell) and _in_reach(cell) and tool.get_voxel(cell) == id:
			_edit(cell, id, AIR)
		mining.reset()


func _placement_error(cell: Vector3i, id: int) -> String:
	if _camp_occupies(cell):
		return "Camp footprint protected"
	var reason := super._placement_error(cell, id)
	if not reason.is_empty():
		return reason
	return ledger.rejection(AIR, id)

func _place(cell: Vector3i, id: int) -> bool:
	var reason := _placement_error(cell, id)
	if not reason.is_empty():
		notice = "Cannot place %s: %s" % [cell, reason]
		return false
	return _edit(cell, AIR, id)

func _edit(cell: Vector3i, before: int, after: int) -> bool:
	if saving or quitting or failed or recovering_edit or not active:
		return false
	if _camp_occupies(cell):
		notice = "Camp footprint protected"
		return false
	if not _editable(cell) or not _in_reach(cell) or tool.get_voxel(cell) != before:
		notice = "Edit target changed or unloaded"
		return false
	var reason: String = ledger.rejection(before, after)
	if reason.is_empty() and after == AIR:
		reason = _gather_denial(before)
	if not reason.is_empty():
		notice = reason
		return false
	if not ledger.begin(cell, before, after):
		_fail("Cannot record edit: " + ledger.error)
		return false
	mining.clear(cell)
	tool.set_voxel(cell, after)
	if tool.get_voxel(cell) != after:
		_fail("Voxel write not confirmed; pending intent retained")
		return false
	_save(false)
	return saving and not failed

func _recover_edit(delta: float) -> void:
	recovery_elapsed += delta
	var cell: Vector3i = ledger.pending.cell
	if ledger.pending.get("kind","")=="creator_edit":
		if _apply_creator_edits(ledger.pending.cells,true):
			_save(false)
		elif not failed and recovery_elapsed>90.0:
			_fail("Creator batch did not stream in; intent retained")
		return
	if ledger.pending.get("kind", "") == "tree_fell":
		if _apply_tree_removal(ledger.pending.cells, true):
			_save(false)
		elif not failed and recovery_elapsed > 90.0:
			_fail("Pending tree cells did not stream in; journal retained")
		return
	if not _editable(cell):
		if recovery_elapsed > 90.0:
			_fail("Pending edit cell did not stream in; journal retained")
		return
	if ledger.pending.get("kind", "") == "fall":
		var destination: Vector3i = ledger.pending.destination
		if not _editable(destination):
			if recovery_elapsed > 90.0:
				_fail("Pending fall destination did not stream in; journal retained")
			return
		if ledger.fall_recovery_action(tool.get_voxel(cell), tool.get_voxel(destination)) == "conflict":
			_fail("Pending fall conflicts with terrain; journal retained")
			return
		if not _apply_fall(cell, destination, int(ledger.pending.before)):
			return
		_save(false)
		return
	var action: String = ledger.recovery_action(tool.get_voxel(cell))
	if action == "conflict" or action == "none":
		_fail("Pending edit conflicts with terrain; journal retained")
		return
	var after: int = ledger.pending.after
	if action == "apply":
		tool.set_voxel(cell, after)
		if tool.get_voxel(cell) != after:
			_fail("Cannot replay pending edit; journal retained")
			return
	_save(false)

func _save(exit_after: bool) -> void:
	if failed:
		return
	super._save(exit_after)

func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST and (failed or (recovering_edit and not saving)):
		# No save is started on an unreplayed pending intent.
		get_tree().quit(1)
		return
	super._notification(what)

func _camp_occupies(cell: Vector3i) -> bool:
	var box := AABB(Vector3(cell), Vector3.ONE)
	for reserved in camp_protected:
		if reserved.intersects(box):
			return true
	return false

func _update_camp(delta: float) -> void:
	if camp_resolved.size() >= CAMP_SITES.size():
		return
	camp_elapsed += delta
	if camp_elapsed < 0.2:
		return
	camp_elapsed = 0.0
	# At most one footprint query per interval; unloaded cells defer placement.
	for site in CAMP_SITES:
		var id: String = site.id
		if camp_resolved.has(id):
			continue
		var result: Dictionary = terrain_query.sample_footprint(site.origin, site.size, 12, -12, site.clearance)
		if result.status == "unloaded":
			return
		if result.status != "ground":
			camp_resolved[id] = result.status
			print("VOXEL CAMP: skipped %s (%s)" % [id, result.status])
			return
		var reserved: AABB = result.protected
		var body := AABB(player.global_position - Vector3(0.36, 0.76, 0.36), Vector3(0.72, 1.52, 0.72))
		if reserved.intersects(body):
			return
		var prop := StaticBody3D.new()
		prop.name = "Camp_" + id
		add_child(prop)
		prop.position = result.center
		var visual: MeshInstance3D = PROPS.tent() if id == "tent" else PROPS.crate()
		prop.add_child(visual)
		var collision := CollisionShape3D.new()
		var shape := BoxShape3D.new()
		shape.size = Vector3(3.9, 1.93, 3.3) if id == "tent" else Vector3(1.04, 0.98, 1.04)
		collision.shape = shape
		collision.position.y = shape.size.y * 0.5
		prop.add_child(collision)
		camp_protected.append(reserved)
		camp_resolved[id] = "placed"
		print("VOXEL CAMP: placed %s at %s" % [id, prop.position])
		return

# Optional slow, conservative edge guard for deliberate bridge construction.
# Check only while grounded on voxel terrain; normal movement is unchanged.
func _allow_horizontal_motion(next: Vector3) -> bool:
	if not _edge_guard_enabled():
		return true
	var standing := _standing_support()
	if standing.is_empty():
		return true
	var support: Vector3i = standing.support
	# Sample inset corners so the capsule does not walk off a narrow bridge.
	for dx in [-0.18, 0.18]:
		for dz in [-0.18, 0.18]:
			var cell := Vector3i(floori(next.x + dx), support.y, floori(next.z + dz))
			var sample: Dictionary = terrain_query.sample_cell(cell)
			if sample.status != "loaded" or not sample.full_support:
				return false
	return true

func _gravity_obstructed(cell: Vector3i) -> bool:
	if _camp_occupies(cell):
		return true
	var body := AABB(player.global_position - Vector3(0.36, 0.76, 0.36), Vector3(0.72, 1.52, 0.72))
	return body.intersects(AABB(Vector3(cell), Vector3.ONE))

func _apply_fall(source: Vector3i, destination: Vector3i, id: int) -> bool:
	mining.clear(source)
	mining.clear(destination)
	# The pending journal owns both cells until native save completion.
	# Recovery can repeat these writes in either partially persisted state.
	if tool.get_voxel(destination) != id:
		tool.set_voxel(destination, id)
	if tool.get_voxel(source) != AIR:
		tool.set_voxel(source, AIR)
	if tool.get_voxel(source) != AIR or tool.get_voxel(destination) != id:
		_fail("Falling block write failed; pending intent retained")
		return false
	return true

func _tick_gravity(delta: float) -> void:
	gravity_elapsed += delta
	if gravity_elapsed < 0.2 or not ledger.pending.is_empty():
		return
	gravity_elapsed = 0.0
	if gravity_index >= gravity_scan.size():
		gravity_scan = ledger.gravity_candidates.keys()
		gravity_index = 0
	# Check only a handful of affected columns each tick. Revisit deferred
	# candidates when their chunks stream in or the player moves away.
	for i in range(8):
		if gravity_index >= gravity_scan.size():
			break
		var cell: Vector3i = gravity_scan[gravity_index]
		gravity_index += 1
		if not ledger.gravity_candidates.has(cell):
			continue
		if cell.y >= 64 or cell.y < -64:
			ledger.gravity_candidates.erase(cell)
			continue
		if player.global_position.distance_to(Vector3(cell) + Vector3.ONE * 0.5) > 32.0:
			continue
		var result: Dictionary = GRAVITY.plan(terrain_query, cell, _gravity_obstructed, maxi(-64, cell.y - 24))
		match result.status:
			"not_gravity", "supported":
				ledger.gravity_candidates.erase(cell)
			"fall":
				if not ledger.begin_fall(cell, result.destination, int(result.id)):
					_fail("Cannot journal falling block: " + ledger.error)
					return
				if _apply_fall(cell, result.destination, int(result.id)):
					_save(false)
				return

func _ore_spawn_position(anchor: Vector3i) -> Dictionary:
	# Check the actual published physics shape: native terrain data can
	# already be edited while the old collider is still present.
	var sphere := SphereShape3D.new()
	sphere.radius = 0.24
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = sphere
	query.collision_mask = 1
	query.exclude = [player.get_rid()]
	for offset in [Vector3i.ZERO, Vector3i.UP, Vector3i.LEFT, Vector3i.RIGHT, Vector3i.FORWARD, Vector3i.BACK]:
		var cell: Vector3i = anchor + offset
		var sample: Dictionary = terrain_query.sample_cell(cell)
		if sample.status != "loaded" or sample.solid or _camp_occupies(cell):
			continue
		var at := Vector3(cell) + Vector3.ONE * 0.5
		if not terrain.is_area_meshed(AABB(Vector3(cell), Vector3.ONE)):
			continue
		query.transform = Transform3D(Basis.IDENTITY, at)
		if get_world_3d().direct_space_state.intersect_shape(query, 1).is_empty():
			return {"position": at}
	return {}

func _tick_ore(delta: float) -> void:
	for key in ore_bodies.keys():
		var body = ore_bodies[key]
		if not is_instance_valid(body):
			ore_bodies.erase(key)
			continue
		var distance: float = body.global_position.distance_to(player.global_position)
		# Physics is presentation only. Out-of-range/unloaded bodies are
		# removed; their extraction anchor remains in the ledger.
		if distance > 40.0 or body.global_position.y < -63.0 or not ledger.ore_drops.has(key):
			body.queue_free()
			ore_bodies.erase(key)
			continue
		if not _editable(Vector3i(body.global_position.floor())):
			body.queue_free()
			ore_bodies.erase(key)
			continue
		if body.age >= 0.45 and distance <= 1.1 and ledger.count(body.ore_id) + int(ledger.ore_drops[key].get("amount", 1)) <= LEDGER.STACK_LIMIT and _can_collect_resource(body.ore_id, body.amount):
			var ray := PhysicsRayQueryParameters3D.create(player.global_position, body.global_position)
			ray.exclude = [player.get_rid()]
			ray.collision_mask = 1
			if not get_world_3d().direct_space_state.intersect_ray(ray).is_empty():
				continue
			if not ledger.begin_collect(int(key)) or not ledger.finish():
				_fail("Ore collection journal failed: " + ledger.error)
				return
			notice = "Collected %d %s" % [body.amount, CATALOG.display_name(body.ore_id)]
			_on_resource_collected(body.ore_id, body.amount)
			body.queue_free()
			ore_bodies.erase(key)
			return
	ore_elapsed += delta
	if ore_elapsed < 0.15 or ore_bodies.size() >= MAX_LIVE_ORE:
		return
	ore_elapsed = 0.0
	if ore_cursor >= ore_scan.size():
		ore_scan = ledger.ore_drops.keys()
		ore_cursor = 0
	for _i in range(12):
		if ore_cursor >= ore_scan.size() or ore_bodies.size() >= MAX_LIVE_ORE:
			break
		var key: int = ore_scan[ore_cursor]
		ore_cursor += 1
		if ore_bodies.has(key) or not ledger.ore_drops.has(key) or not _drop_spawn_allowed(key):
			continue
		var drop: Dictionary = ledger.ore_drops[key]
		var anchor: Vector3i = drop.cell
		if player.global_position.distance_to(Vector3(anchor) + Vector3.ONE * 0.5) > 30.0:
			continue
		var spawn := _ore_spawn_position(anchor)
		if spawn.is_empty():
			continue
		var body = ORE_PICKUP.new()
		body.configure(key, int(drop.id), int(drop.get("amount", 1)))
		add_child(body)
		body.global_position = spawn.position
		ore_bodies[key] = body
		if recent_ore.has(key):
			recent_ore.erase(key)
			var direction: Vector3 = player.global_position - body.global_position
			direction.y = 0.0
			body.launch(direction.normalized())

func _update_cracks() -> void:
	if crack_material == null:
		crack_material = StandardMaterial3D.new()
		crack_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		crack_material.cull_mode = BaseMaterial3D.CULL_DISABLED
		crack_material.albedo_color = Color("#292621")
	var visible := {}
	# Damage memory is capped at 128; only nearby loaded blocks get meshes.
	for cell in mining.damaged.keys():
		var entry: Dictionary = mining.damaged[cell]
		if player.global_position.distance_squared_to(Vector3(cell) + Vector3.ONE * 0.5) > 18.0 * 18.0:
			continue
		var sample: Dictionary = terrain_query.sample_cell(cell)
		if sample.status != "loaded":
			continue
		if sample.id != entry.id:
			mining.clear(cell)
			continue
		if visible.size() >= 32:
			continue
		var stage: int = MINING.stage(mining.progress_at(cell, int(entry.id)))
		if stage <= 0:
			continue
		var key := Vector2i(int(entry.id), stage)
		visible[cell] = true
		if not crack_meshes.has(key):
			crack_meshes[key] = CRACK_MESH.make_mesh(key.x, key.y)
		var node: MeshInstance3D = crack_nodes.get(cell)
		if not is_instance_valid(node):
			node = MeshInstance3D.new()
			node.material_override = crack_material
			node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			add_child(node)
			node.position = Vector3(cell)
			crack_nodes[cell] = node
		if node.mesh != crack_meshes[key]:
			node.mesh = crack_meshes[key]
	for cell in crack_nodes.keys():
		if not visible.has(cell):
			crack_nodes[cell].queue_free()
			crack_nodes.erase(cell)

func _on_edit_committed(_record: Dictionary, _recovered: bool) -> void:
	pass

func _drop_spawn_allowed(_key: int) -> bool:
	return true

func _apply_tree_removal(cells: Array, replay: bool) -> bool:
	# Validate the complete batch before mutating any cell. On recovery
	# any subset may already be air; unexpected third values fail closed.
	for entry in cells:
		var cell: Vector3i = entry.cell
		if not _editable(cell):
			return false
		var actual: int = tool.get_voxel(cell)
		if actual != entry.id and not (replay and actual == AIR):
			_fail("Tree removal conflicts with terrain; journal retained")
			return false
	for entry in cells:
		var cell: Vector3i = entry.cell
		mining.clear(cell)
		if tool.get_voxel(cell) != AIR:
			tool.set_voxel(cell, AIR)
		if tool.get_voxel(cell) != AIR:
			_fail("Tree voxel write failed; journal retained")
			return false
	return true

# Opt-in RPG policy hooks. Existing sandbox scenes keep their original rules.
func _gather_denial(_id: int) -> String:
	return ""

func _can_collect_resource(_id: int, _amount: int) -> bool:
	return true

func _on_resource_collected(_id: int, _amount: int) -> void:
	pass

func _world_ray_origin(screen: Vector2) -> Vector3:
	return camera.project_ray_origin(screen)

# Both mouse and touch use the same validated voxel rays and edit paths.
func _aim_screen() -> Vector2:
	return get_viewport().get_mouse_position()

func _mining_input_held() -> bool:
	return Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT)

func _edge_guard_enabled() -> bool:
	return Input.is_physical_key_pressed(KEY_SHIFT)

func _apply_creator_edits(cells:Array,replay:bool)->bool:
	for entry in cells:
		var cell:Vector3i=entry.cell
		if not _editable(cell):
			return false
		var actual:int=tool.get_voxel(cell)
		if actual!=entry.before and not (replay and actual==entry.after):
			_fail("Creator edit terrain conflict; intent retained")
			return false
	for entry in cells:
		var cell:Vector3i=entry.cell
		mining.clear(cell)
		if tool.get_voxel(cell)!=entry.after:
			tool.set_voxel(cell,entry.after)
		if tool.get_voxel(cell)!=entry.after:
			_fail("Creator edit write failed; intent retained")
			return false
	return true

func _preview_break_mode()->bool:
	return mining_armed
