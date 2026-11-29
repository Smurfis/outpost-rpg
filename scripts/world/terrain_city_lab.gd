extends Node3D
## Standalone in-engine lab; deliberately never reads/writes RPG saves.
const Plan = preload("res://scripts/world/terrain_city_lab_plan.gd")
const Mesher = preload("res://scripts/world/city_lab_mesher.gd")
const Prefab = preload("res://scripts/world/city_lab_prefab.gd")
const Edits = preload("res://scripts/world/city_lab_edits.gd")
const Dungeon = preload("res://scripts/world/city_lab_dungeon_connectors.gd")
const Pack = preload("res://scripts/world/city_lab_dungeon_pack.gd")
const Site = preload("res://scripts/world/city_lab_site.gd")
const Inhabitants = preload("res://scripts/world/city_inhabitants.gd")
const PopulationMarkers = preload("res://scripts/world/city_population_markers.gd")
const VoxelStep = preload("res://scripts/world/voxel_step.gd")
var pack_codec := Pack.new()
var module_name: LineEdit
var loop_density: SpinBox
var socket_checks: Array[CheckBox] = []
var module_weight: SpinBox
var prefab := Prefab.new()
var edits := Edits.new()
var mesher := Mesher.new()
var regional_architecture := "goblin"
var meshes: Dictionary = {}
var selection: Array[Vector3i] = []
var copied: Dictionary = {}
var turns := 0
var select_mode: OptionButton
var material_select: OptionButton
var y_offset: SpinBox
var edit_status: Label
var marker: MeshInstance3D
var unsaved := false
var plan := Plan.new()
var city: Node3D
var player: CharacterBody3D
var camera: Camera3D
var status: Label
var grid := AStarGrid2D.new()
var path: Array[Vector2i] = []
var seed_value := 64012
var region_x: int = 0
var region_z: int = 0
var angle := 0.75
var zoom := 44.0
var material := preload("res://scripts/world/voxel_block_material.gd").create()
var city_ready := false
var inhabitants: RefCounted
var inhabitant_root: Node3D
var inhabitant_save_path := ""
var inhabitant_save_safe := false
var inhabitant_save_timer := 0.0
var mobile_preview := false
var build_started_ms: int = 0

func _ready() -> void:
	mobile_preview = OS.has_feature("android") or OS.has_feature("city_lab_mobile") or OS.get_cmdline_user_args().has("--lab-mobile")
	get_tree().auto_accept_quit = false
	var environment := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("#263944")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("#d7dfed")
	env.ambient_light_energy = 0.65
	environment.environment = env
	add_child(environment)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-53,-35,0)
	sun.light_energy = 1.15
	sun.shadow_enabled = false
	add_child(sun)
	camera = Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.current = true
	add_child(camera)
	marker = MeshInstance3D.new()
	marker.visible = false
	var highlight := StandardMaterial3D.new()
	highlight.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	highlight.albedo_color = Color(0.95,0.72,0.2,0.24)
	highlight.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	marker.material_override = highlight
	add_child(marker)
	player = CharacterBody3D.new()
	player.collision_layer = 2
	player.collision_mask = 1
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.3
	capsule.height = 1.5
	var player_shape := CollisionShape3D.new()
	player_shape.shape = capsule
	player_shape.position.y = 0.75
	player.add_child(player_shape)
	add_child(player)
	_box(player,Vector3(0,0.43,0),Vector3(0.62,0.85,0.62),Color("#d2a650"))
	_box(player,Vector3(0,1.07,0),Vector3(0.66,0.55,0.66),Color("#f1d5a2"))
	_box(player,Vector3(0,1.4,0),Vector3(0.72,0.14,0.72),Color("#88423b"))
	_ui()
	var returning := get_tree().has_meta(Site.META)
	if returning:
		var site: Dictionary = get_tree().get_meta(Site.META)
		seed_value = site["seed"]
		region_x = site["rx"]
		region_z = site["rz"]
		regional_architecture = str(site.get("architecture","temperate"))
		get_tree().remove_meta(Site.META)
	elif get_tree().has_meta("expansion_city_context"):
		var context: Dictionary = get_tree().get_meta("expansion_city_context")
		seed_value = context["seed"]
		region_x = context["rx"]
		region_z = context["rz"]
		regional_architecture = str(context.get("architecture","temperate"))
		get_tree().remove_meta("expansion_city_context")
	mesher.set_architecture(regional_architecture)
	edits.architecture = regional_architecture
	_build()
	if returning and city_ready:
		player.position = _standing(plan.goal)
		_update_camera()
		edit_status.text = "Returned to the city keep"

func _box(parent: Node3D, at: Vector3, size: Vector3, color: Color) -> void:
	var instance := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mesh.material = mat
	instance.mesh = mesh
	parent.add_child(instance)
	instance.position = at

func _ui() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	var panel := PanelContainer.new()
	panel.position = Vector2(12,12)
	layer.add_child(panel)
	var column := VBoxContainer.new()
	panel.add_child(column)
	status = Label.new()
	status.add_theme_font_size_override("font_size",18)
	column.add_child(status)
	if mobile_preview:
		_mobile_ui(column)
		return
	var help := Label.new()
	help.text = "Click / tap ground to walk | WASD | Q/E rotate | wheel zoom"
	column.add_child(help)
	var bar := HBoxContainer.new()
	column.add_child(bar)
	for entry in ["New seed","Previous seed","Reload","Rotate left","Rotate right","Zoom in","Zoom out","Go to keep","Far region"]:
		var button := Button.new()
		button.text = entry
		button.custom_minimum_size = Vector2(85,42)
		bar.add_child(button)
		match entry:
			"New seed": button.pressed.connect(_next_seed)
			"Previous seed": button.pressed.connect(_previous_seed)
			"Reload": button.pressed.connect(_reload)
			"Rotate left": button.pressed.connect(func(): angle -= PI/4)
			"Rotate right": button.pressed.connect(func(): angle += PI/4)
			"Zoom in": button.pressed.connect(func(): zoom = maxf(18.0,zoom-6.0))
			"Zoom out": button.pressed.connect(func(): zoom = minf(100.0,zoom+6.0))
			"Go to keep": button.pressed.connect(func(): _route(plan.goal))
			"Far region": button.pressed.connect(_far_region)

	var world_row := HBoxContainer.new()
	column.add_child(world_row)
	_tool(world_row,"Explore world",_open_expansion_world)
	_add_creator_ui(column)
	_add_connector_ui(column)

func _mobile_ui(column: VBoxContainer) -> void:
	status.custom_minimum_size.x = 700
	status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var first := HBoxContainer.new()
	column.add_child(first)
	_mobile_button(first,"New city",_next_seed)
	_mobile_button(first,"Previous",_previous_seed)
	_mobile_button(first,"Go to keep",func(): _route(plan.goal))
	_mobile_button(first,"Enter dungeon",_enter_keep_dungeon)
	var second := HBoxContainer.new()
	column.add_child(second)
	_mobile_button(second,"Rotate left",func(): angle -= PI/4)
	_mobile_button(second,"Rotate right",func(): angle += PI/4)
	_mobile_button(second,"Zoom +",func(): zoom = maxf(18.0,zoom-6.0))
	_mobile_button(second,"Zoom -",func(): zoom = minf(100.0,zoom+6.0))
	_mobile_button(second,"Dungeon Lab",_open_dungeon)
	var world_row := HBoxContainer.new()
	column.add_child(world_row)
	_mobile_button(world_row,"Explore world",_open_expansion_world)
	edit_status = Label.new()
	edit_status.text = "Tap terrain to walk. Developer editing is PC-only."
	edit_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(edit_status)
	print("CITY LAB MOBILE CONTROLS READY")

func _mobile_button(parent: HBoxContainer, label_text: String, action: Callable) -> void:
	var button := Button.new()
	button.text = label_text
	button.custom_minimum_size = Vector2(120,56)
	button.add_theme_font_size_override("font_size",20)
	button.pressed.connect(action)
	parent.add_child(button)

func _add_creator_ui(column: VBoxContainer) -> void:
	var tools := HBoxContainer.new()
	column.add_child(tools)
	select_mode = OptionButton.new()
	for name_value in ["Walk","Select solid","Select adjacent air"]:
		select_mode.add_item(name_value)
	tools.add_child(select_mode)
	material_select = OptionButton.new()
	for name_value in ["Grass","Road","Stone","Dark stone","Wood","Leaves","Red cloth"]:
		material_select.add_item(name_value)
	material_select.select(2)
	tools.add_child(material_select)
	y_offset = SpinBox.new()
	y_offset.min_value = -16
	y_offset.max_value = 16
	y_offset.value = 0
	y_offset.prefix = "Y "
	tools.add_child(y_offset)
	_tool(tools,"Fill",func(): _fill(material_select.selected))
	_tool(tools,"Erase",func(): _fill(-1))
	_tool(tools,"Undo",_undo)
	_tool(tools,"Save world",_save)
	var assets := HBoxContainer.new()
	column.add_child(assets)
	_tool(assets,"Capture",_capture)
	_tool(assets,"Rotate prefab",_rotate)
	_tool(assets,"Stamp",_stamp)
	_tool(assets,"Export prefab",_export_prefab)
	_tool(assets,"Import prefab",_import_prefab)
	_tool(assets,"Clear selection",_clear_selection)
	edit_status = Label.new()
	edit_status.text = "Creator: select two corners, then fill, erase or capture."
	column.add_child(edit_status)

func _add_connector_ui(column: VBoxContainer) -> void:
	var row := HBoxContainer.new()
	column.add_child(row)
	var hint := Label.new()
	hint.text = "Module sockets:"
	row.add_child(hint)
	for direction in ["N","E","S","W"]:
		var check := CheckBox.new()
		check.text = direction
		row.add_child(check)
		socket_checks.append(check)
	module_weight = SpinBox.new()
	module_weight.min_value = 1
	module_weight.max_value = 100
	module_weight.value = 5
	module_weight.prefix = "Weight "
	row.add_child(module_weight)
	_tool(row,"Export module",_export_module)
	_tool(row,"Dungeon Lab",_open_dungeon)
	var pack_row := HBoxContainer.new()
	column.add_child(pack_row)
	module_name = LineEdit.new()
	module_name.placeholder_text = "module_name"
	module_name.text = "custom_room"
	module_name.custom_minimum_size = Vector2(150,0)
	pack_row.add_child(module_name)
	loop_density = SpinBox.new()
	loop_density.min_value = 0
	loop_density.max_value = 100
	loop_density.value = 22
	loop_density.prefix = "Loops % "
	pack_row.add_child(loop_density)
	_tool(pack_row,"Add to pack",_add_module_to_pack)
	_tool(pack_row,"Update pack loops",_update_pack_loops)
	_tool(pack_row,"Enter keep dungeon",_enter_keep_dungeon)

func _captured_module(id: String) -> Dictionary:
	if copied.is_empty(): return {}
	var sockets: Array = []
	for d in range(4):
		if socket_checks[d].button_pressed:
			sockets.append({"direction":d,"type":"stone_corridor"})
	return {"schema_version":1,"id":id,"weight":int(module_weight.value),"prefab":copied,"sockets":sockets}

func _read_pack() -> Dictionary:
	var path_name := "user://city_lab_dungeon_pack.json"
	if not FileAccess.file_exists(path_name): return pack_codec.empty_pack()
	return pack_codec.normalize(edits.read_json(path_name))

func _add_module_to_pack() -> void:
	var pack := _read_pack()
	if pack.is_empty():
		edit_status.text = "Existing pack invalid; it was not overwritten"
		return
	var asset := _captured_module("creator:"+module_name.text.strip_edges())
	pack["loop_percent"] = int(loop_density.value)
	var updated := pack_codec.with_asset(pack,asset)
	if updated.is_empty():
		edit_status.text = "Module rejected: name, duplicate ID, geometry, sockets or pack limit"
		return
	var ok := edits.write_json("user://city_lab_dungeon_pack.json",updated)
	edit_status.text = "Pack saved: %d modules" % updated["modules"].size() if ok else "Pack write failed"

func _update_pack_loops() -> void:
	var pack := _read_pack()
	if pack.is_empty():
		edit_status.text = "Invalid pack; not overwritten"
		return
	pack["loop_percent"] = int(loop_density.value)
	var ok := edits.write_json("user://city_lab_dungeon_pack.json",pack)
	edit_status.text = "Pack loop density updated" if ok else "Pack write failed"

func _export_module() -> void:
	if copied.is_empty():
		edit_status.text = "Capture a 15 x 5 x 15 module first"
		return
	var asset := _captured_module("creator:custom_module")
	var validator := Dungeon.new()
	if not validator.register_asset(asset):
		edit_status.text = "Invalid module: check size, central 3x3 openings, floor and connectivity"
		return
	var ok := edits.write_json("user://city_lab_connector.json",asset)
	edit_status.text = "Module exported. Open Dungeon Lab and Import module." if ok else "Module export failed"

func _enter_keep_dungeon() -> void:
	if not city_ready: return
	if _player_cell() != plan.goal:
		_route(plan.goal)
		edit_status.text = "Walk to the keep, then select Enter keep dungeon again"
		return
	if unsaved and not _save(): return
	if inhabitant_save_safe and not _save_inhabitants(): return
	var context := Site.new().context(seed_value,region_x,region_z)
	context["architecture"] = regional_architecture
	get_tree().set_meta(Site.META,context)
	get_tree().change_scene_to_file("res://scenes/city_lab_dungeon_preview.tscn")

func _open_dungeon() -> void:
	if unsaved and not _save(): return
	if inhabitant_save_safe and not _save_inhabitants(): return
	get_tree().change_scene_to_file("res://scenes/city_lab_dungeon_preview.tscn")

func _tool(parent: HBoxContainer, label: String, action: Callable) -> void:
	var button := Button.new()
	button.text = label
	button.custom_minimum_size = Vector2(0,36)
	button.pressed.connect(action)
	parent.add_child(button)

func _clear_selection() -> void:
	selection.clear()
	marker.visible = false

func _select(p: Vector3i) -> void:
	p.y += int(y_offset.value)
	if not prefab.inside(p):
		edit_status.text = "Selection outside city bounds"
		return
	if selection.size() == 2: selection.clear()
	selection.append(p)
	var other: Vector3i = selection.back()
	var box := prefab.bounds(selection[0],other)
	var shape := BoxMesh.new()
	shape.size = box.size+Vector3.ONE*0.025
	marker.mesh = shape
	marker.position = box.get_center()
	marker.visible = true
	edit_status.text = "Selection: %s to %s" % [str(selection[0]),str(other)]

func _fill(value: int) -> void:
	if not city_ready or selection.is_empty(): return
	var patch: Dictionary = {}
	for p in prefab.selection(selection[0],selection.back()): patch[p] = value
	_apply(patch)

func _capture() -> void:
	if not city_ready or selection.is_empty(): return
	var captured := prefab.capture(plan.blocks,selection[0],selection.back())
	if captured.is_empty():
		edit_status.text = "Capture rejected: empty or larger than 24 blocks per axis"
		return
	copied = captured
	turns = 0
	edit_status.text = "Prefab captured: %d blocks" % copied["voxels"].size()

func _rotate() -> void:
	turns = posmod(turns+1,4)
	edit_status.text = "Prefab rotation: %d degrees" % (turns*90)

func _stamp() -> void:
	if not city_ready or selection.is_empty() or copied.is_empty(): return
	_apply(prefab.stamp(copied,selection[0],turns))

func _apply(patch: Dictionary) -> void:
	if inhabitants != null and inhabitant_save_safe and not inhabitants.allows_patch(patch):
		edit_status.text = "Edit rejected: an inhabitant uses this floor or passage"
		return
	if not city_ready or not edits.apply(plan,patch,_player_cell()):
		edit_status.text = "Edit rejected: empty, too large, or blocks required navigation"
		return
	unsaved = true
	_refresh_after_edit(patch)

func _undo() -> void:
	if not city_ready: return
	if inhabitants != null and inhabitant_save_safe and not edits.undo_stack.is_empty() and not inhabitants.allows_patch(edits.undo_stack.back()):
		edit_status.text = "Undo rejected: an inhabitant uses this floor or passage"
		return
	var patch := edits.undo(plan,_player_cell())
	if patch.is_empty():
		edit_status.text = "Nothing safe to undo"
		return
	unsaved = true
	_refresh_after_edit(patch)

func _refresh_after_edit(patch: Dictionary) -> void:
	path.clear()
	# Snap to current valid cell before recalculating paths.
	player.position = _standing(_player_cell())
	var dirty := edits.dirty_sections(patch)
	for key: Vector3i in dirty:
		var cells: Array = []
		var origin := key*Mesher.SECTION
		for z in range(Mesher.SECTION):
			for y in range(Mesher.SECTION):
				for x in range(Mesher.SECTION):
					var p := origin+Vector3i(x,y,z)
					if plan.blocks.has(p): cells.append(p)
		_render_section(key,cells)
	_rebuild_grid()
	_refresh_inhabitants()
	edit_status.text = "Edit applied: %d overlay blocks, %d dirty sections; save world" % [edits.changes.size(),dirty.size()]

func _save() -> bool:
	if not city_ready: return false
	var ok := edits.write_json(edits.filename(seed_value,region_x,region_z),edits.encode(seed_value,region_x,region_z))
	if ok: unsaved = false
	if ok and inhabitants != null: ok = _save_inhabitants()
	edit_status.text = "City edits saved" if ok else "Save failed; edits remain in memory"
	return ok

func _export_prefab() -> void:
	if copied.is_empty(): return
	var ok := edits.write_json("user://city_lab_prefab.json",copied)
	edit_status.text = "Prefab exported: user://city_lab_prefab.json" if ok else "Prefab export failed"

func _import_prefab() -> void:
	var value: Variant = edits.read_json("user://city_lab_prefab.json")
	if prefab.decode(value).is_empty():
		edit_status.text = "Prefab missing or invalid"
		return
	copied = value
	turns = 0
	edit_status.text = "Prefab imported; select an anchor and Stamp"

func _far_region() -> void:
	if unsaved and not _save(): return
	region_x = 1000000000000 if region_x == 0 else 0
	region_z = -1000000000000 if region_x != 0 else 0
	_build()

func _next_seed() -> void:
	if unsaved and not _save(): return
	seed_value += 1
	_build()

func _previous_seed() -> void:
	if unsaved and not _save(): return
	seed_value -= 1
	_build()

func _reload() -> void:
	if unsaved and not _save(): return
	_build()

func _build() -> void:
	if city_ready and inhabitants != null: _save_inhabitants()
	build_started_ms = Time.get_ticks_msec()
	city_ready = false
	unsaved = false
	_clear_selection()
	meshes.clear()
	path.clear()
	if city != null:
		remove_child(city)
		city.queue_free()
	city = Node3D.new()
	add_child(city)
	if not plan.generate(seed_value,region_x,region_z,regional_architecture):
		status.text = "City validation failed for seed %d — choose New seed" % seed_value
		return
	edits.reset(plan.blocks)
	var save_path := edits.filename(seed_value,region_x,region_z)
	if FileAccess.file_exists(save_path):
		var saved: Variant = edits.decode(edits.read_json(save_path),seed_value,region_x,region_z)
		if saved == null or (not saved.is_empty() and not edits.apply(plan,saved,plan.start,false)):
			status.text = "Saved overlay invalid; not overwritten. Choose another region."
			return
	var buckets := mesher.bucket(plan.blocks)
	var face_count := 0
	var quad_count := 0
	for key: Vector3i in buckets:
		var result := _render_section(key,buckets[key])
		face_count += int(result["exposed"])
		quad_count += result["quads"].size()
	_rebuild_grid()
	inhabitant_save_path = edits.filename(seed_value,region_x,region_z).trim_suffix(".json")+"_inhabitants.json"
	_spawn_inhabitants()
	player.position = _standing(plan.start)
	_update_camera()
	status.text = "%s CITY LAB | %d | Region %d,%d | %d lots | %d BSP rooms | %d meshes | %d/%d quads" % [regional_architecture.capitalize(),seed_value,region_x,region_z,plan.districts.size(),plan.rooms.size(),meshes.size(),quad_count,face_count]

	city_ready = true
	if mobile_preview:
		status.text = "%s CITY LAB | Seed %d | %d meshes | %d ms build" % [regional_architecture.capitalize(),seed_value,meshes.size(),Time.get_ticks_msec()-build_started_ms]
	print("CITY LAB READY: ",status.text)

func _spawn_inhabitants(saved: Variant = null) -> void:
	if is_instance_valid(inhabitant_root):
		inhabitant_root.queue_free()
	inhabitant_root = Node3D.new()
	inhabitant_root.name = "Inhabitants"
	city.add_child(inhabitant_root)
	inhabitants = Inhabitants.new()
	var identity := edits._identity(seed_value,region_x,region_z)
	if saved == null and FileAccess.file_exists(inhabitant_save_path):
		saved = edits.read_json(inhabitant_save_path)
		if saved == null:
			inhabitant_save_safe = false
			push_warning("Invalid inhabitant save; preserved without overwrite")
			return
	inhabitant_save_safe = inhabitants.configure(plan,inhabitant_root,grid,identity,saved)
	if not inhabitant_save_safe:
		push_warning("Inhabitant save does not match city; preserved without overwrite")

func _refresh_inhabitants() -> void:
	# Edits may change reachable positions; stop using stale paths. Preserve the
	# previous saved record if the new marker set no longer matches it.
	var saved: Variant = inhabitants.encode() if inhabitants != null and inhabitant_save_safe else null
	plan.population_markers = PopulationMarkers.new().build(plan)
	_spawn_inhabitants(saved)

func _save_inhabitants() -> bool:
	if not inhabitant_save_safe or inhabitants == null: return false
	return edits.write_json(inhabitant_save_path,inhabitants.encode())

func _render_section(key: Vector3i, cells: Array) -> Dictionary:
	if meshes.has(key):
		var previous: MeshInstance3D = meshes[key]
		city.remove_child(previous)
		previous.queue_free()
		meshes.erase(key)
	var result := mesher.rectangles(plan.blocks,cells,key)
	if not result["quads"].is_empty():
		var instance := MeshInstance3D.new()
		instance.mesh = mesher.build_mesh(result)
		instance.material_override = material
		var body := StaticBody3D.new()
		body.collision_layer = 1
		body.collision_mask = 0
		var shape := CollisionShape3D.new()
		shape.shape = instance.mesh.create_trimesh_shape()
		body.add_child(shape)
		instance.add_child(body)
		city.add_child(instance)
		instance.position = Vector3(key*Mesher.SECTION)
		meshes[key] = instance
	return result

func _rebuild_grid() -> void:
	grid.clear()
	grid.region = Rect2i(0,0,Plan.SIZE,Plan.SIZE)
	grid.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_NEVER
	grid.update()
	for z in range(Plan.SIZE):
		for x in range(Plan.SIZE):
			var cell := Vector2i(x,z)
			if not plan.walkable(cell): grid.set_point_solid(cell,true)

func _standing(p: Vector2i) -> Vector3:
	return Vector3(p.x+0.5,plan.height_at(p)+1.0,p.y+0.5)

func _player_cell() -> Vector2i:
	return Vector2i(floori(player.position.x),floori(player.position.z))

func _route(to: Vector2i) -> void:
	if not city_ready or not plan.walkable(to) or not plan.walkable(_player_cell()): return
	path.clear()
	for cell in grid.get_id_path(_player_cell(),to):
		path.append(cell)
	if not path.is_empty(): path.pop_front()

func _pick(screen: Vector2) -> void:
	var origin := camera.project_ray_origin(screen)
	var direction := camera.project_ray_normal(screen)
	# Stop at first occupied voxel rather than selecting through visible walls.
	if not city_ready: return
	var previous := Vector3i(floori(origin.x),floori(origin.y),floori(origin.z))
	for i in range(1200):
		var point := origin+direction*(i*0.125)
		var voxel := Vector3i(floori(point.x),floori(point.y),floori(point.z))
		if not plan.blocks.has(voxel):
			previous = voxel
			continue
		if not mobile_preview and select_mode != null and select_mode.selected != 0:
			_select(voxel if select_mode.selected == 1 else previous)
			return
		var cell := Vector2i(voxel.x,voxel.z)
		if plan.walkable(cell) and voxel.y == plan.height_at(cell):
			_route(cell)
		return

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_LEFT: _pick(event.position)
		elif event.button_index == MOUSE_BUTTON_WHEEL_UP: zoom = maxf(18.0,zoom-4.0)
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN: zoom = minf(100.0,zoom+4.0)
	elif event is InputEventScreenTouch and event.pressed and not ProjectSettings.get_setting("input_devices/pointing/emulate_mouse_from_touch",true):
		_pick(event.position)
	elif event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_Q: angle -= PI/4
		elif event.keycode == KEY_E: angle += PI/4
		else:
			var d := Vector2i.ZERO
			match event.keycode:
				KEY_W: d = Vector2i(0,-1)
				KEY_S: d = Vector2i(0,1)
				KEY_A: d = Vector2i(-1,0)
				KEY_D: d = Vector2i(1,0)
			if d != Vector2i.ZERO: _route(_player_cell()+d)

func _update_camera() -> void:
	var target := player.position+Vector3(0,1,0)
	camera.position = target+Vector3(cos(angle)*62,65,sin(angle)*62)
	camera.look_at(target,Vector3.UP)
	camera.size = zoom

func _physics_process(delta: float) -> void:
	if player == null or camera == null: return
	if city_ready and inhabitants != null and inhabitant_save_safe:
		inhabitants.update(delta)
		inhabitant_save_timer += delta
		if inhabitant_save_timer >= 10.0:
			inhabitant_save_timer = 0.0
			if not _save_inhabitants(): push_warning("Could not save city inhabitants")
	if not city_ready: return
	var direction := Vector3.ZERO
	if not path.is_empty():
		var target := _standing(path[0])
		var horizontal := Vector3(target.x-player.position.x,0,target.z-player.position.z)
		if horizontal.length() < 0.12 and absf(player.position.y-target.y)<0.18:
			path.pop_front()
		elif horizontal.length_squared()>0.0001:
			direction = horizontal.normalized()
	var grounded := player.is_on_floor()
	player.velocity.x = direction.x*4.0
	player.velocity.z = direction.z*4.0
	player.velocity.y = -0.1 if grounded else player.velocity.y-18.0*delta
	player.move_and_slide()
	if grounded and player.is_on_wall() and direction.length_squared()>0.01:
		VoxelStep.try_step(player,direction*4.0*delta,1.05)
	_update_camera()

func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		if city_ready and inhabitant_save_safe: _save_inhabitants()
		if not unsaved or _save(): get_tree().quit()
	elif what == NOTIFICATION_APPLICATION_PAUSED:
		if city_ready and inhabitant_save_safe: _save_inhabitants()
		if unsaved: _save()

func _open_expansion_world() -> void:
	if unsaved and not _save(): return
	if inhabitant_save_safe and not _save_inhabitants(): return
	if not get_tree().has_meta("expansion_world_context"):
		get_tree().set_meta("expansion_world_context",{"seed":seed_value,"x":region_x*88+44,"z":region_z*88+44})
	get_tree().change_scene_to_file("res://scenes/expansion_world_preview.tscn")
