extends "res://scripts/debug/voxel_tools_lab.gd"
## Opt-in gameplay bridge: original Outpost adventurer art, native voxel
## collision and editing. Does not start legacy RPG systems or touch their saves.
const ART = preload("res://scripts/voxel/voxel_character.gd")
const MINING = preload("res://scripts/world/voxel_block_mining.gd")
var mining = MINING.new()
var mining_armed := false
var rig: Node3D
var limbs: Array[Node3D] = []
var walk_phase := 0.0

func _database_filename() -> String:
	return "outpost_playtest_seed64012_v1.sqlite"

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

func _add_art(id: String, parent: Node3D, at: Vector3) -> MeshInstance3D:
	var part := ART.create_part(id)
	if part != null:
		part.position = at
		parent.add_child(part)
	return part

func _process(delta: float) -> void:
	super._process(delta)
	if is_instance_valid(player) and is_instance_valid(label):
		label.text = label.text.replace("VOXEL TOOLS LAB", "OUTPOST | EDITABLE WORLD")
		label.text = label.text.replace("RMB break/place", "Hold RMB mine / click place")

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_RIGHT and not build_mode:
		mining_armed = event.pressed and active and not failed and not saving and not quitting and test_mode.is_empty()
		if not mining_armed:
			mining.reset()
			if notice.begins_with("Mining "):
				notice = "Mining cancelled"
		return
	super._unhandled_input(event)
	if build_mode:
		mining_armed = false
		mining.reset()

func _physics_process(delta: float) -> void:
	super._physics_process(delta)
	if not active or failed or saving or quitting or not test_mode.is_empty():
		mining_armed = false
		mining.reset()
		return
	_animate_adventurer(delta)
	if build_mode or not mining_armed or not Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT):
		mining_armed = false
		mining.reset()
		if notice.begins_with("Mining "):
			notice = "Mining cancelled"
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
	var mouse := get_viewport().get_mouse_position()
	var hit = tool.raycast(camera.project_ray_origin(mouse), camera.project_ray_normal(mouse), camera.far)
	if hit == null:
		mining.reset()
		notice = "No voxel targeted"
		return
	var cell: Vector3i = hit.position
	if not _in_reach(cell) or not _editable(cell):
		mining.reset()
		notice = "Mining target out of reach or not loaded"
		return
	var id: int = tool.get_voxel(cell)
	if MINING.hardness(id) <= 0.0:
		mining.reset()
		notice = "Block cannot be mined"
		return
	var progress: float = mining.advance(cell, id, 1.0, delta)
	notice = "Mining %s: %d%%" % ["wood" if id == WOOD else "stone", floori(progress * 100.0)]
	if progress >= 1.0:
		# Recheck immediately before changing the authoritative voxel.
		if _editable(cell) and _in_reach(cell) and tool.get_voxel(cell) == id:
			tool.set_voxel(cell, AIR)
			notice = "Removed " + str(cell) if tool.get_voxel(cell) == AIR else "Mining write failed"
		mining.reset()
