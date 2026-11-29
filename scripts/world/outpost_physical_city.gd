extends Node3D
## Experimental physical WFC settlement within the real Outpost overworld.
## Its source plan is generated on a worker; Godot meshes and colliders are
## created on the main thread and published together after the build finishes.
const PLAN = preload("res://scripts/world/terrain_city_lab_plan.gd")
const MESHER = preload("res://scripts/world/city_lab_mesher.gd")
const INHABITANTS = preload("res://scripts/world/city_inhabitants.gd")
const EDITS = preload("res://scripts/world/city_lab_edits.gd")
const ORIGIN := Vector3i(80,0,-260)
const SEED := 64012
const SAVE := "user://world_prototype_city_inhabitants_v1.json"
const IDENTITY := "outpost-physical-city-v1:64012:80:-260"
var hero: CharacterBody3D
var game: Node3D
var thread := Thread.new()
var started := false
var city_ready := false
var building := false
var failed := false
var plan
var mesher := MESHER.new()
var material := preload("res://scripts/world/voxel_block_material.gd").create()
var stage: Node3D
var buckets: Dictionary = {}
var pending: Array = []
var ramp: Dictionary = {}
var grid := AStarGrid2D.new()
var inhabitants
var save_safe := false
var save_clock := 0.0
var peak_build_usec := 0

func setup(game_node: Node3D, player: CharacterBody3D) -> void:
	game = game_node
	hero = player
	mesher.set_architecture("goblin")

func _generate():
	var candidate := PLAN.new()
	return candidate if candidate.generate(SEED,0,0,"goblin") else null

func _physics_process(delta: float) -> void:
	if not is_instance_valid(hero) or failed: return
	if not started and Vector2(hero.global_position.x-(ORIGIN.x+44),hero.global_position.z-(ORIGIN.z+44)).length()<200.0:
		started = true
		thread.start(_generate)
	if started and thread.is_started() and not thread.is_alive():
		plan = thread.wait_to_finish()
		if plan == null:
			failed = true
			push_error("Experimental physical city generation failed")
			return
		_prepare()
	if building:
		for i in 2:
			if pending.is_empty():
				_finish()
				break
			_build_one()
	if city_ready and inhabitants != null and save_safe:
		inhabitants.update(delta)
		save_clock += delta
		if save_clock >= 10.0:
			save_clock = 0.0
			_save_inhabitants()

func _prepare() -> void:
	# Five-wide one-voxel steps run from the south gate to a submerged landing.
	var gate := Vector2i(44,87)
	var gate_height: int = plan.height_at(gate)
	for distance in range(1,gate_height+5):
		var floor_y := gate_height-distance
		for x in range(42,47):
			var z := 87+distance
			ramp[Vector2i(x,z)] = floor_y+1
			for y in range(-7,floor_y+1): plan.blocks[Vector3i(x,y,z)] = 1 if y == floor_y else 3
	buckets = mesher.bucket(plan.blocks)
	pending = buckets.keys()
	stage = Node3D.new()
	stage.position = Vector3(ORIGIN)
	stage.name = "PhysicalSettlement"
	building = true

func _build_one() -> void:
	var started_at := Time.get_ticks_usec()
	var key: Vector3i = pending.pop_back()
	var data := mesher.rectangles(plan.blocks,buckets[key],key)
	if not data.quads.is_empty():
		var node := MeshInstance3D.new()
		node.mesh = mesher.build_mesh(data)
		node.material_override = material
		node.position = Vector3(key*MESHER.SECTION)
		var body := StaticBody3D.new()
		body.collision_layer = 1
		body.collision_mask = 0
		var collider := CollisionShape3D.new()
		collider.shape = node.mesh.create_trimesh_shape()
		body.add_child(collider)
		node.add_child(body)
		stage.add_child(node)
	peak_build_usec = maxi(peak_build_usec,Time.get_ticks_usec()-started_at)

func _finish() -> void:
	building = false
	buckets.clear()
	grid.region = Rect2i(0,0,PLAN.SIZE,PLAN.SIZE)
	grid.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_NEVER
	grid.update()
	for z in PLAN.SIZE:
		for x in PLAN.SIZE:
			var p := Vector2i(x,z)
			if not plan.walkable(p): grid.set_point_solid(p,true)
	var saved: Variant = null
	var codec := EDITS.new()
	if FileAccess.file_exists(SAVE): saved = codec.read_json(SAVE)
	inhabitants = INHABITANTS.new()
	if FileAccess.file_exists(SAVE) and saved == null:
		push_warning("Prototype city inhabitant save invalid; preserving it")
	else:
		save_safe = inhabitants.configure(plan,stage,grid,IDENTITY,saved)
		if not save_safe: push_warning("Prototype city inhabitant save mismatch; preserving it")
	add_child(stage)
	city_ready = true
	if game.hud != null: game.hud.toast("A walled settlement lies ahead.")
	print("PHYSICAL WFC CITY READY sections=",stage.get_child_count()," peak_build_ms=",peak_build_usec/1000.0)

func is_land_at(x: float,z: float) -> bool:
	if not city_ready: return false
	var local := Vector2i(floori(x)-ORIGIN.x,floori(z)-ORIGIN.z)
	return (local.x>=0 and local.y>=0 and local.x<PLAN.SIZE and local.y<PLAN.SIZE) or ramp.has(local)

func surface_y_at(x: float,z: float) -> float:
	var local := Vector2i(floori(x)-ORIGIN.x,floori(z)-ORIGIN.z)
	if ramp.has(local): return float(ramp[local])
	if local.x>=0 and local.y>=0 and local.x<PLAN.SIZE and local.y<PLAN.SIZE: return float(plan.height_at(local)+1)
	return -1000.0

func _save_inhabitants() -> bool:
	return save_safe and inhabitants != null and EDITS.new().write_json(SAVE,inhabitants.encode())

func _exit_tree() -> void:
	if thread.is_started(): thread.wait_to_finish()
	if save_safe: _save_inhabitants()
	if stage != null and not stage.is_inside_tree(): stage.free()
