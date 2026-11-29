extends Node3D
## Experimental physical WFC settlement within the real Outpost overworld.
## Its source plan is generated on a worker; Godot meshes and colliders are
## created on the main thread and published together after the build finishes.
const PLAN = preload("res://scripts/world/terrain_city_lab_plan.gd")
const MESHER = preload("res://scripts/world/city_lab_mesher.gd")
const GOBLIN_VISUAL = preload("res://scripts/world/goblin_city_visual.gd")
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
var pending: Array = []
var map_columns: Dictionary = {}
var publication_ticks := 0
var pending_teleport := Vector2.INF
var worker_usec := 0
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

# Worker owns the plan and all expensive rectangle reconstruction until join.
# It never creates mesh, scene, physics or navigation resources.
func _generate() -> Dictionary:
	var started_at := Time.get_ticks_usec()
	var candidate := PLAN.new()
	if not candidate.generate(SEED,0,0,"goblin"): return {}
	var approach: Dictionary = {}
	var gate_height: int = candidate.height_at(Vector2i(44,87))
	for distance in range(1,gate_height+5):
		var floor_y := gate_height-distance
		for x in range(42,47):
			var z := 87+distance
			approach[Vector2i(x,z)] = floor_y+1
			for y in range(-7,floor_y+1):
				candidate.blocks[Vector3i(x,y,z)] = 1 if y == floor_y else 3
	var local_mesher := MESHER.new()
	local_mesher.set_architecture("goblin")
	var buckets: Dictionary = local_mesher.bucket(candidate.blocks)
	var sections: Array = []
	for key: Vector3i in buckets:
		var data: Dictionary = local_mesher.rectangles(candidate.blocks,buckets[key],key)
		if not data.quads.is_empty(): sections.append({"key":key,"data":data})
	# Actual topmost occupied block is also the map's relief silhouette.
	var columns: Dictionary = {}
	for p: Vector3i in candidate.blocks:
		var cell := Vector2i(p.x,p.z)
		if not columns.has(cell) or p.y > int(columns[cell].y):
			columns[cell] = {"y":p.y,"material":int(candidate.blocks[p])}
	return {"plan":candidate,"ramp":approach,"sections":sections,"columns":columns,"usec":Time.get_ticks_usec()-started_at}

func _physics_process(delta: float) -> void:
	if not is_instance_valid(hero) or failed: return
	if not started and (pending_teleport.is_finite() or Vector2(hero.global_position.x-(ORIGIN.x+44),hero.global_position.z-(ORIGIN.z+44)).length()<200.0):
		started = true
		if thread.start(_generate) != OK:
			failed = true
			push_error("Experimental physical city worker could not start")
			return
	if started and thread.is_started() and not thread.is_alive():
		var result: Dictionary = thread.wait_to_finish()
		if result.is_empty():
			failed = true
			push_error("Experimental physical city generation failed")
			return
		plan = result.plan
		ramp = result.ramp
		pending = result.sections
		map_columns = result.columns
		worker_usec = int(result.usec)
		_prepare()
	if publication_ticks > 0:
		publication_ticks -= 1
		if publication_ticks == 0:
			city_ready = true
			if inhabitants!=null and save_safe:
				for marker: Dictionary in inhabitants.markers:
					var actor: Node3D=inhabitants.nodes[marker.id]
					var placeholders: Array=[]
					for child in actor.get_children():
						if child is MeshInstance3D: placeholders.append(child)
					GOBLIN_VISUAL.attach(actor,marker,placeholders)
			if is_instance_valid(game.map_service):
				game.map_service.invalidate_terrain_region(map_bounds())
			if game.hud != null: game.hud.toast("A walled settlement lies ahead.")
			print("PHYSICAL WFC CITY READY sections=",stage.get_child_count()," worker_ms=",worker_usec/1000.0," peak_build_ms=",peak_build_usec/1000.0)
	if building:
		# At most one mesh/shape allocation per physics tick.
		if pending.is_empty():
			_finish()
		else:
			_build_one()
	if city_ready and pending_teleport.is_finite():
		_complete_teleport()
	if city_ready and inhabitants != null and save_safe:
		inhabitants.update(delta)
		save_clock += delta
		if save_clock >= 10.0:
			save_clock = 0.0
			_save_inhabitants()

func _prepare() -> void:
	stage = Node3D.new()
	stage.position = Vector3(ORIGIN)
	stage.name = "PhysicalSettlement"
	building = true

func _build_one() -> void:
	var started_at := Time.get_ticks_usec()
	var entry: Dictionary = pending.pop_back()
	var key: Vector3i = entry.key
	var data: Dictionary = entry.data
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
	# Do not advertise land or start actor updates until physics has had time
	# to register the newly attached static bodies.
	publication_ticks = 2

func map_bounds() -> Rect2i:
	var bounds := Rect2i(Vector2i(ORIGIN.x,ORIGIN.z),Vector2i(PLAN.SIZE,PLAN.SIZE))
	for cell: Vector2i in ramp:
		bounds = bounds.merge(Rect2i(Vector2i(ORIGIN.x+cell.x,ORIGIN.z+cell.y),Vector2i.ONE))
	return bounds

# The old city remains an opt-in experiment. Do not let a GM jump or
# movement reach its unregistered colliders while generation is pending.
func contains_candidate(x: float,z: float) -> bool:
	var local := Vector2(x-ORIGIN.x,z-ORIGIN.z)
	return Rect2(0,0,PLAN.SIZE,PLAN.SIZE).has_point(local) or Rect2(42,87,5,32).has_point(local)

func queue_teleport(x: float,z: float) -> bool:
	if failed or not contains_candidate(x,z): return false
	pending_teleport = Vector2(x,z)
	if game.controls != null: game.controls.cancel()
	hero.stop_interaction_move()
	hero.velocity = Vector3.ZERO
	hero.knockback_velocity = Vector3.ZERO
	return true

func cancel_teleport() -> void:
	pending_teleport = Vector2.INF

func admits_motion(at: Vector3,to: Vector3) -> bool:
	if pending_teleport.is_finite(): return false
	if city_ready or failed: return true
	if contains_candidate(at.x,at.z):
		queue_teleport(at.x,at.z)
		return false
	for d: Vector2 in [Vector2(-0.4,-0.4),Vector2(0.4,-0.4),Vector2(-0.4,0.4),Vector2(0.4,0.4)]:
		if contains_candidate(to.x+d.x,to.z+d.y): return false
	return true

func _complete_teleport() -> void:
	var requested := Vector2i(floori(pending_teleport.x)-ORIGIN.x,floori(pending_teleport.y)-ORIGIN.z)
	var best := Vector2i(-1,-1)
	var best_distance := INF
	if ramp.has(requested):
		best = requested
	else:
		for z in PLAN.SIZE:
			for x in PLAN.SIZE:
				var cell := Vector2i(x,z)
				if not plan.walkable(cell): continue
				var distance := float(cell.distance_squared_to(requested))
				if distance < best_distance:
					best_distance = distance
					best = cell
	pending_teleport = Vector2.INF
	if best.x < 0: return
	var x := ORIGIN.x+best.x+0.5
	var z := ORIGIN.z+best.y+0.5
	var y := maxf(surface_y_at(x,z)+0.45,-3.60)
	hero.global_position = Vector3(x,y,z)
	hero.velocity = Vector3.ZERO
	hero.knockback_velocity = Vector3.ZERO
	game.camera_focus_smooth = Vector3.ZERO
	if game.hud != null: game.hud.toast("Settlement destination ready.")

func map_cell_at(x: int,z: int) -> Dictionary:
	if not city_ready: return {}
	var local := Vector2i(x-ORIGIN.x,z-ORIGIN.z)
	if not map_columns.has(local): return {}
	var column: Dictionary = map_columns[local]
	var floor_y: float = surface_y_at(x+0.5,z+0.5)
	var top_y := float(column.y)+1.0
	var material_id := int(column.material)
	var water := floor_y < -2.82 and top_y < -2.82
	return {"height":-2.82 if water else top_y,"ground_height":floor_y,"ground_tile":5 if material_id==1 else 0,"zone":"water" if water else "inland","map_color":mesher.palette[material_id]}

func map_marker() -> Dictionary:
	if not city_ready: return {}
	var x := ORIGIN.x+44
	var z := ORIGIN.z+87
	return {"id":"settlement:"+IDENTITY,"label":"Goblin settlement","position":Vector3(x+0.5,surface_y_at(x+0.5,z+0.5),z+0.5)}

func is_land_at(x: float,z: float) -> bool:
	if not city_ready: return false
	var local := Vector2i(floori(x)-ORIGIN.x,floori(z)-ORIGIN.z)
	return (local.x>=0 and local.y>=0 and local.x<PLAN.SIZE and local.y<PLAN.SIZE) or ramp.has(local)

func surface_y_at(x: float,z: float) -> float:
	if plan == null: return -1000.0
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
