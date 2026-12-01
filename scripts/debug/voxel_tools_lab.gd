extends Node3D
## Isolated Voxel Tools evaluation. No native class names in static type hints:
## the existing Outpost project must still parse without the optional extension.

const BLOCK_CATALOG = preload("res://scripts/world/voxel_block_catalog.gd")
const SHAPE_MESH = preload("res://scripts/world/voxel_shape_mesh.gd")
const SEED := 64012
const TYPE_CHANNEL := 0
const AIR := 0
const STONE := 1
const WOOD := 2
const VIEW_DISTANCE := 48
const BOOT_TRACE=preload("res://scripts/debug/native_startup_trace.gd")
func _boot_mark(stage:String)->void:
	if bool(get_tree().root.get_meta("outpost_native_loading",false)):
		BOOT_TRACE.mark(stage)

const EDIT_REACH := 7.0
const TEST_ADD := Vector3i(3, 12, 3)
const TEST_REMOVE := Vector3i(3, -8, 3)
const REQUIRED := ["VoxelTerrain", "VoxelViewer", "VoxelMesherBlocky",
	"VoxelBlockyLibrary", "VoxelBlockyModelEmpty", "VoxelBlockyModelCube", "VoxelBlockyModelMesh",
	"VoxelGeneratorNoise2D", "VoxelStreamSQLite", "VoxelBuffer"]

var terrain
var tool
var viewer: Node3D
var player: CharacterBody3D
var camera: Camera3D
var label: Label
var lab_label_clock:=0.0
var active := false
var failed := false
var build_mode := false
var saving := false
var quitting := false
var test_mode := ""
var test_slot := "default"
var test_started := false
var elapsed := 0.0
var notice := ""
var selected := WOOD
var last_jump := -10000
var save_tracker
var save_elapsed := 0.0

func _ready() -> void:
	get_tree().auto_accept_quit = false
	_make_hud()
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--voxel-lab-test="):
			test_mode = arg.get_slice("=", 1)
		elif arg.begins_with("--voxel-lab-slot="):
			test_slot = arg.get_slice("=", 1)
	if not test_slot.is_valid_identifier() or test_mode not in ["", "write", "read"]:
		_fail("Invalid lab test arguments")
		return
	for class_name_string in REQUIRED:
		if not ClassDB.class_exists(class_name_string) or not ClassDB.can_instantiate(class_name_string):
			_fail("Voxel Tools not installed: missing " + class_name_string)
			return
	if ClassDB.class_get_integer_constant("VoxelBuffer", "CHANNEL_TYPE") != TYPE_CHANNEL:
		_fail("Unexpected voxel TYPE channel")
		return
	_boot_mark("creating voxel terrain")
	_make_world()
	if failed:
		return
	_boot_mark("creating player and viewer")
	_make_player()
	_boot_mark("player and viewer initialized")
	notice = "Waiting for streamed terrain collision"

func _make_hud() -> void:
	var canvas := CanvasLayer.new()
	add_child(canvas)
	label = Label.new()
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.position = Vector2(12, 10)
	label.add_theme_color_override("font_outline_color", Color.BLACK)
	label.add_theme_constant_override("outline_size", 5)
	canvas.add_child(label)
	label.text = "Voxel Tools lab"

func _database_filename() -> String:
	return "world_seed64012_v1.sqlite"

func _make_world() -> void:
	var light := DirectionalLight3D.new()
	light.rotation_degrees = Vector3(-55, -35, 0)
	light.light_energy = 1.15
	add_child(light)
	var world_environment := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("#8aa4bf")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("#b5c5db")
	env.ambient_light_energy = 0.65
	world_environment.environment = env
	add_child(world_environment)
	_boot_mark("creating terrain material and block models")
	var material: Material = _make_terrain_material()
	var library = ClassDB.instantiate("VoxelBlockyLibrary")
	library.add_model(ClassDB.instantiate("VoxelBlockyModelEmpty"))
	for id in BLOCK_CATALOG.MODEL_IDS:
		var model
		if BLOCK_CATALOG.shape(id) == "cube":
			model = ClassDB.instantiate("VoxelBlockyModelCube")
		else:
			model = ClassDB.instantiate("VoxelBlockyModelMesh")
			model.mesh = SHAPE_MESH.make_mesh(id)
			# Native raycast provides conservative candidates; the playtest
			# refines these against the same triangles used for collision.
			var boxes: Array[AABB] = [AABB(Vector3.ZERO, Vector3.ONE)]
			model.collision_aabbs = boxes
			model.culls_neighbors = false
		model.color = BLOCK_CATALOG.tint(id)
		model.set_material_override(0, material)
		model.set_mesh_collision_enabled(0, true)
		library.add_model(model)
	_boot_mark("baking block library")
	library.bake()
	var mesher = ClassDB.instantiate("VoxelMesherBlocky")
	mesher.library = library
	# Only this untextured native evaluation terrain opts in. The official
	# upstream binary stays the default and cannot silently pass this gate.
	if "--native-greedy" in OS.get_cmdline_user_args():
		if not mesher.has_method("set_outpost_untextured_greedy"):
			_fail("Native greedy requires the experimental Outpost Voxel Tools build")
			return
		mesher.call("set_outpost_untextured_greedy",true)
		if not bool(mesher.call("get_outpost_untextured_greedy")):
			_fail("Native greedy configuration rejected")
			return
		print("NATIVE TERRAIN GREEDY ENABLED (uniform-color untextured faces)")
	_boot_mark("creating generator")
	var generator = null
	if not _stream_only_probe():
		generator = _create_generator()
		if generator == null:
			_fail("Unable to create voxel generator")
			return
	var stream = ClassDB.instantiate("VoxelStreamSQLite")
	var folder := "user://voxel_tools_lab"
	DirAccess.make_dir_recursive_absolute(folder)
	var filename := _database_filename()
	if not test_mode.is_empty():
		filename = "test_" + test_slot + ".sqlite"
	var db_path:=folder.path_join(filename)
	var seed_error:=_prepare_stream_probe(db_path)
	if not seed_error.is_empty():
		_fail(seed_error)
		return
	stream.database_path = ProjectSettings.globalize_path(db_path)
	terrain = ClassDB.instantiate("VoxelTerrain")
	terrain.name = "VoxelTerrain"
	terrain.bounds = _terrain_bounds()
	terrain.max_view_distance = _native_view_distance()
	terrain.generate_collisions = true
	if generator!=null:
		terrain.generator = generator
	elif _stream_only_probe():
		print("NATIVE CRASH ISOLATION: SQLite stream only; no scripted generator")
	terrain.mesher = mesher
	terrain.stream = stream
	_boot_mark("registering terrain with voxel engine")
	add_child(terrain)
	tool = terrain.get_voxel_tool()
	_boot_mark("terrain registered")
	tool.channel = TYPE_CHANNEL

func _create_generator():
	var noise := FastNoiseLite.new()
	noise.seed = SEED
	noise.frequency = 0.025
	var generator = ClassDB.instantiate("VoxelGeneratorNoise2D")
	generator.channel = TYPE_CHANNEL
	generator.height_start = -4.0
	generator.height_range = 8.0
	generator.noise = noise
	return generator

func _make_player() -> void:
	player = CharacterBody3D.new()
	player.name = "LabPlayer"
	player.position = Vector3(0.5, 14.0, 0.5)
	add_child(player)
	var collider := CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.32
	capsule.height = 1.5
	collider.shape = capsule
	player.add_child(collider)
	var visual := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(0.6, 1.4, 0.6)
	visual.mesh = box
	var material := StandardMaterial3D.new()
	material.albedo_color = Color("#456ba8")
	visual.material_override = material
	player.add_child(visual)
	viewer = ClassDB.instantiate("VoxelViewer") as Node3D
	viewer.set("view_distance", _native_view_distance())
	viewer.set("requires_collisions", true)
	viewer.set("requires_visuals", true)
	player.add_child(viewer)
	camera = Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = 19.0
	camera.far = 72.0
	camera.position = Vector3(14, 18, 14)
	player.add_child(camera)
	camera.look_at(player.global_position)
	camera.current = true

func _physics_process(delta: float) -> void:
	if failed or not is_instance_valid(player) or quitting:
		return
	elapsed += delta
	if not active:
		var query := PhysicsRayQueryParameters3D.create(Vector3(0.5, 13, 0.5), Vector3(0.5, -20, 0.5))
		query.exclude = [player.get_rid()]
		var hit := get_world_3d().direct_space_state.intersect_ray(query)
		if not hit.is_empty():
			var ground: Vector3 = hit["position"]
			player.global_position = ground + Vector3.UP * 0.8
			active = true
			_boot_mark("initial terrain collider ready")
			notice = "Terrain collision ready"
		elif elapsed > 60.0:
			_fail("Timed out waiting for terrain collision")
		return
	if not test_mode.is_empty():
		if not test_started and _editable(TEST_ADD) and _editable(TEST_REMOVE):
			test_started = true
			_run_test()
		elif not test_started and elapsed > 90.0:
			_fail("Timed out waiting for test voxels")
		return
	if saving:
		return
	var horizontal := _movement_input()
	var right := camera.global_basis.x
	var forward := camera.global_basis.z
	right.y = 0
	forward.y = 0
	var direction := (right.normalized() * horizontal.x + forward.normalized() * horizontal.y).limit_length()
	var velocity_xz := direction * _movement_speed() + _horizontal_impulse(delta)
	var next := player.global_position + velocity_xz * delta
	# Never advance into unmeshed space. Viewer follows physical player, not camera.
	if not _motion_path_ready(player.global_position,next):
		velocity_xz = Vector3.ZERO
	player.velocity.x = velocity_xz.x
	player.velocity.z = velocity_xz.z
	if not player.is_on_floor():
		player.velocity.y -= 18.0 * delta
	elif player.velocity.y < 0.0:
		player.velocity.y = 0.0
	player.move_and_slide()
	if player.position.y < -55.0:
		_fail("Player fell below lab bounds; restart the isolated lab")

func _allow_horizontal_motion(_next: Vector3) -> bool:
	return true

func _process(delta: float) -> void:
	if saving:
		save_elapsed += delta
		if save_tracker.is_aborted():
			saving = false
			quitting = false
			_fail("Voxel save aborted")
		elif save_tracker.is_complete():
			saving = false
			notice = "Save tasks complete"
			if quitting:
				print("VOXEL LAB SAVE COMPLETE")
				get_tree().quit(0)
		elif save_elapsed > 60.0:
			saving = false
			quitting = false
			_fail("Voxel save timed out; restart not requested")
	lab_label_clock+=delta
	if is_instance_valid(player) and is_instance_valid(label) and label.visible and lab_label_clock>=0.25:
		lab_label_clock=0.0
		label.text = "VOXEL TOOLS LAB | %s | %d FPS\nWASD move | Space jump | B build mode | RMB break/place | LMB place in build | 1/2 material | F5 save | Esc save & quit\n%s | %s\n%s" % [
			RenderingServer.get_current_rendering_method(), Engine.get_frames_per_second(),
			("BUILD: " + ("WOOD" if selected == WOOD else "STONE")) if build_mode else "BREAK", str(player.global_position.snapped(Vector3(0.1, 0.1, 0.1))), notice]

func _unhandled_input(event: InputEvent) -> void:
	if failed or not active or saving or quitting or not test_mode.is_empty():
		return
	if event is InputEventKey and event.pressed and not event.echo:
		match event.physical_keycode:
			KEY_B:
				build_mode = not build_mode
				notice = "Build mode: click a nearby block face" if build_mode else "Break mode"
			KEY_1: selected = STONE
			KEY_2: selected = WOOD
			KEY_F5: _save(false)
			KEY_ESCAPE: _save(true)
			KEY_SPACE:
				var now := Time.get_ticks_msec()
				if build_mode and not player.is_on_floor() and now - last_jump < 450:
					var cell := Vector3i((player.global_position - Vector3.UP * 1.15).floor())
					_place(cell, selected)
					last_jump = -10000
				elif player.is_on_floor():
					player.velocity.y = 7.0
					last_jump = now
	if event is InputEventMouseButton and event.pressed and (event.button_index == MOUSE_BUTTON_RIGHT or (build_mode and event.button_index == MOUSE_BUTTON_LEFT)):
		var origin := camera.project_ray_origin(event.position)
		var direction := camera.project_ray_normal(event.position)
		var hit = tool.raycast(origin, direction, camera.far)
		if hit == null:
			notice = "No voxel targeted"
			return
		var cell: Vector3i = hit.position
		if build_mode:
			cell = hit.previous_position
			_place(cell, selected)
		elif _in_reach(cell) and _editable(cell) and tool.get_voxel(cell) != AIR:
			tool.set_voxel(cell, AIR)
			notice = "Removed " + str(cell)
		else:
			notice = "Block not editable or out of reach"

func _editable(cell: Vector3i) -> bool:
	return tool.is_area_editable(AABB(Vector3(cell), Vector3.ONE))

func _in_reach(cell: Vector3i) -> bool:
	return player.global_position.distance_to(Vector3(cell) + Vector3.ONE * 0.5) <= EDIT_REACH

func _placement_error(cell: Vector3i, id: int) -> String:
	if not BLOCK_CATALOG.is_placeable(id):
		return "Invalid block material"
	if not _in_reach(cell):
		return "Outside reach (7 blocks)"
	if not _editable(cell):
		return "Target chunk not editable yet"
	if tool.get_voxel(cell) != AIR:
		return "Target already occupied"
	# Conservative player bounds; no placement inside the body.
	var body_box := AABB(player.global_position - Vector3(0.36, 0.76, 0.36), Vector3(0.72, 1.52, 0.72))
	if body_box.intersects(AABB(Vector3(cell), Vector3.ONE)):
		return "Would intersect player"
	for offset in [Vector3i.LEFT, Vector3i.RIGHT, Vector3i.UP, Vector3i.DOWN, Vector3i.FORWARD, Vector3i.BACK]:
		if _editable(cell + offset) and tool.get_voxel(cell + offset) != AIR:
			return ""
	return "No adjacent solid block"

func _place(cell: Vector3i, id: int) -> bool:
	var reason := _placement_error(cell, id)
	if not reason.is_empty():
		notice = "Cannot place %s: %s" % [cell, reason]
		print("VOXEL LAB: " + notice)
		return false
	tool.set_voxel(cell, id)
	var written: bool = tool.get_voxel(cell) == id
	notice = "Placed " + str(cell) if written else "Voxel write did not persist in memory: " + str(cell)
	print("VOXEL LAB: " + notice)
	return written

func _run_test() -> void:
	# Separate database and deterministic sentinels: no production save edits.
	if test_mode == "write":
		if tool.get_voxel(TEST_ADD) != AIR or tool.get_voxel(TEST_REMOVE) != STONE:
			_fail("Test slot is not fresh; choose a new slot")
			return
		tool.set_voxel(TEST_ADD, WOOD)
		tool.set_voxel(TEST_REMOVE, AIR)
	elif test_mode == "read":
		pass
	if tool.get_voxel(TEST_ADD) != WOOD or tool.get_voxel(TEST_REMOVE) != AIR:
		_fail("Voxel sentinel mismatch: " + test_mode)
		return
	print("VOXEL LAB TEST PASS: " + test_mode)
	_save(true)

func _save(exit_after: bool) -> void:
	if not is_instance_valid(terrain) or saving:
		return
	save_tracker = terrain.save_modified_blocks()
	if save_tracker == null:
		_fail("Save tracker unavailable")
		return
	save_elapsed = 0.0
	saving = true
	quitting = exit_after
	notice = "Saving modified blocks..."

func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		if saving:
			quitting = true
		elif is_instance_valid(terrain):
			_save(true)
		else:
			get_tree().quit()

func _fail(message: String) -> void:
	failed = true
	notice = message
	active = false
	if is_instance_valid(label):
		label.text = message
	_boot_mark("ERROR: "+message)
	push_error(message)
	if not test_mode.is_empty() or (DisplayServer.get_name() == "headless" and not bool(get_tree().root.get_meta("outpost_native_loading",false))):
		get_tree().quit(1)

func _movement_input() -> Vector2:
	return Vector2(
		float(Input.is_physical_key_pressed(KEY_D))-float(Input.is_physical_key_pressed(KEY_A)),
		float(Input.is_physical_key_pressed(KEY_S))-float(Input.is_physical_key_pressed(KEY_W)))

func _horizontal_impulse(_delta: float) -> Vector3:
	return Vector3.ZERO

func _make_terrain_material() -> Material:
	var material := StandardMaterial3D.new()
	material.vertex_color_use_as_albedo = true
	material.roughness = 1.0
	return material

func _movement_speed() -> float:
	return 4.5

func _native_view_distance() -> int:
	return VIEW_DISTANCE

## Sweep the streamed footprint and sample the edge policy at high speed.
## Normal-speed path retains the original single sample.
func _motion_path_ready(start:Vector3,finish:Vector3)->bool:
	var steps:=maxi(1,ceili(start.distance_to(finish)/0.25))
	for i in range(1,steps+1):
		var at:=start.lerp(finish,float(i)/float(steps))
		if not terrain.is_area_meshed(AABB(at-Vector3(1,2,1),Vector3(2,4,2))) or not _allow_horizontal_motion(at):
			return false
	return true

func _stream_only_probe()->bool:
	return false

func _prepare_stream_probe(_path:String)->String:
	return ""

func _terrain_bounds()->AABB:
	return AABB(Vector3(-1048576,-64,-1048576),Vector3(2097152,128,2097152))

func _probe_motion_admitted(_at:Vector3)->bool:
	return true
