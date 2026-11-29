extends Node3D
## Isolated world exploration prototype. Render coordinates stay local.
const Data = preload("res://scripts/world/expansion_terrain_data.gd")
const Builder = preload("res://scripts/world/expansion_chunk_mesh.gd")
const Atlas = preload("res://scripts/world/expansion_atlas.gd")
const Profiler = preload("res://scripts/world/world_lab_profiler.gd")
const META := "expansion_world_context"
const CITY_META := "expansion_city_context"
const SCENE := "res://scenes/expansion_world_preview.tscn"
const CITY := "res://scenes/terrain_city_lab.tscn"
const SAFE := 999999999900000
var data := Data.new()
var builder := Builder.new()
var seed_value := 64012
var origin_x: int = 0
var origin_z: int = 0
var local_position := Vector2(0.5,0.5)
var chunks: Dictionary = {}
var pending: Array = []
var radius := 3
var chunk_root: Node3D
var player: MeshInstance3D
var camera: Camera3D
var material := preload("res://scripts/world/voxel_block_material.gd").create(0.30)
var status: Label
var held := Vector2.ZERO
var target_site: Dictionary = {}
var enter_button: Button
var ready_printed := false
var site_timer := 0.0
var metrics_timer := 0.0
var metrics: Label
var metrics_enabled := false
var profiler := Profiler.new()
var chunk_memory_bytes := 0

func _ready() -> void:
	if OS.has_feature("android") or OS.get_cmdline_user_args().has("--lab-mobile"): radius = 2
	metrics_enabled = OS.get_environment("OUTPOST_WORLD_PERF") == "1" or OS.get_cmdline_user_args().has("--world-perf")
	if get_tree().has_meta(META):
		var context: Dictionary = get_tree().get_meta(META)
		get_tree().remove_meta(META)
		seed_value = context["seed"]
		origin_x = context["x"]
		origin_z = context["z"]
	data = Data.new(seed_value)
	var environment := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("#7dacc4")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("#e0e9f2")
	env.ambient_light_energy = 0.75
	environment.environment = env
	add_child(environment)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-55,-30,0)
	sun.light_energy = 1.1
	add_child(sun)
	chunk_root = Node3D.new()
	add_child(chunk_root)
	player = MeshInstance3D.new()
	var body := BoxMesh.new()
	body.size = Vector3(0.8,1.4,0.8)
	var body_mat := StandardMaterial3D.new()
	body_mat.albedo_color = Color("#f1bb59")
	body.material = body_mat
	player.mesh = body
	add_child(player)
	camera = Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = 40.0
	camera.current = true
	add_child(camera)
	_ui()
	_schedule()
	_update_position()

func world_x() -> int:
	return origin_x+floori(local_position.x)

func world_z() -> int:
	return origin_z+floori(local_position.y)

func _schedule() -> void:
	var center := data.chunk_at(world_x(),world_z())
	var wanted: Dictionary = {}
	for dz in range(-radius,radius+1):
		for dx in range(-radius,radius+1):
			var cx: int = center[0]+dx
			var cz: int = center[1]+dz
			var key := data.chunk_key(cx,cz)
			wanted[key] = [cx,cz,absi(dx)+absi(dz)]
	for key in chunks.keys():
		if not wanted.has(key):
			var instance: MeshInstance3D = chunks[key]["node"]
			chunk_memory_bytes -= int(chunks[key].get("bytes", 0))
			chunk_root.remove_child(instance)
			instance.queue_free()
			chunks.erase(key)
	pending.clear()
	for key in wanted:
		if not chunks.has(key): pending.append(wanted[key])
	pending.sort_custom(func(a,b): return a[2]<b[2])

func _load_one() -> void:
	if pending.is_empty(): return
	var started := Time.get_ticks_usec()
	var address: Array = pending.pop_front()
	var cx: int = address[0]
	var cz: int = address[1]
	var instance := MeshInstance3D.new()
	instance.mesh = builder.build(data,cx,cz)
	profiler.chunk_built(Time.get_ticks_usec() - started)
	instance.material_override = material
	chunk_root.add_child(instance)
	instance.position = Vector3(cx*Data.SIZE-origin_x,0,cz*Data.SIZE-origin_z)
	var bytes: int = instance.mesh.surface_get_array_len(0) * 40
	chunk_memory_bytes += bytes
	chunks[data.chunk_key(cx,cz)] = {"node":instance,"cx":cx,"cz":cz,"bytes":bytes}
	if not ready_printed:
		ready_printed = true
		print("EXPANSION WORLD READY")

func _rebase() -> void:
	var dx := floori(local_position.x/64.0)*64
	var dz := floori(local_position.y/64.0)*64
	if absi(dx)<64 and absi(dz)<64: return
	origin_x += dx
	origin_z += dz
	profiler.origin_shifts += 1
	local_position -= Vector2(dx,dz)
	for entry in chunks.values():
		var node: MeshInstance3D = entry["node"]
		node.position = Vector3(int(entry["cx"])*Data.SIZE-origin_x,0,int(entry["cz"])*Data.SIZE-origin_z)

func _jump(x: int,z: int) -> void:
	for entry in chunks.values():
		var instance: MeshInstance3D = entry["node"]
		chunk_root.remove_child(instance)
		instance.queue_free()
	chunks.clear()
	chunk_memory_bytes = 0
	profiler.teleports += 1
	origin_x = clampi(x,-SAFE,SAFE)
	origin_z = clampi(z,-SAFE,SAFE)
	local_position = Vector2(0.5,0.5)
	held = Vector2.ZERO
	_schedule()
	_update_position()

func _update_position() -> void:
	var sample := data.column(world_x(),world_z())
	var height := maxf(float(sample["height"]),Data.SEA)
	player.position = Vector3(local_position.x,height+0.7,local_position.y)
	var target := player.position
	camera.position = target+Vector3(45,58,45)
	camera.look_at(target,Vector3.UP)
	target_site = data.site_at(world_x(),world_z())
	var distance := Vector2(int(target_site["x"])-world_x(),int(target_site["z"])-world_z()).length()
	enter_button.disabled = not bool(target_site["available"]) or distance > 12.0
	status.text = "X %d  Z %d | %s | %s | chunks %d/%d\nSite: %s (%d blocks; atlas jump available)" % [world_x(),world_z(),sample["biome"],"sailing" if int(sample["height"])<Data.SEA else "exploring",chunks.size(),(radius*2+1)*(radius*2+1),target_site["architecture"] if target_site["available"] else "none",roundi(distance)]

func _process(delta: float) -> void:
	profiler.frame(delta)
	_load_one()
	var direction := held
	if Input.is_physical_key_pressed(KEY_W): direction.y -= 1
	if Input.is_physical_key_pressed(KEY_S): direction.y += 1
	if Input.is_physical_key_pressed(KEY_A): direction.x -= 1
	if Input.is_physical_key_pressed(KEY_D): direction.x += 1
	if direction != Vector2.ZERO:
		var before := data.chunk_at(world_x(),world_z())
		var previous := local_position
		local_position += direction.normalized()*12.0*minf(delta,0.05)
		var after := data.chunk_at(world_x(),world_z())
		if absi(world_x()) > SAFE or absi(world_z()) > SAFE or not chunks.has(data.chunk_key(after[0],after[1])):
			local_position = previous
		else:
			_rebase()
			if before != after: _schedule()
	site_timer += delta
	if site_timer >= 0.1:
		site_timer = 0.0
		_update_position()
	metrics_timer += delta
	if metrics != null and metrics_timer >= 0.5:
		metrics_timer = 0.0
		var draw_calls := RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)
		metrics.text = profiler.label(chunks.size(), pending.size(), chunk_memory_bytes, 0, draw_calls)

func _button(parent: HBoxContainer,label_text: String,action: Callable) -> Button:
	var button := Button.new()
	button.text = label_text
	button.custom_minimum_size = Vector2(80,46)
	button.pressed.connect(action)
	parent.add_child(button)
	return button

func _direction(parent: HBoxContainer,label_text: String,direction: Vector2) -> void:
	var button := Button.new()
	button.text = label_text
	button.custom_minimum_size = Vector2(80,56)
	button.button_down.connect(func(): held = direction)
	button.button_up.connect(func(): held = Vector2.ZERO)
	parent.add_child(button)

func _ui() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	var panel := PanelContainer.new()
	panel.position = Vector2(12,12)
	layer.add_child(panel)
	var col := VBoxContainer.new()
	panel.add_child(col)
	status = Label.new()
	col.add_child(status)
	var row := HBoxContainer.new()
	col.add_child(row)
	_button(row,"World atlas",_open_atlas)
	_button(row,"Nearest site",func(): _jump(target_site["x"],target_site["z"]))
	enter_button = _button(row,"Enter site",_enter_site)
	_button(row,"City lab",_back)
	var movement := HBoxContainer.new()
	col.add_child(movement)
	_direction(movement,"W",Vector2(0,-1))
	_direction(movement,"A",Vector2(-1,0))
	_direction(movement,"S",Vector2(0,1))
	_direction(movement,"D",Vector2(1,0))
	if metrics_enabled:
		metrics = Label.new()
		metrics.custom_minimum_size.x = 650.0
		metrics.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		col.add_child(metrics)

func _open_atlas() -> void:
	held = Vector2.ZERO
	var atlas := Atlas.new()
	atlas.configure(seed_value,world_x(),world_z())
	atlas.destination.connect(_jump)
	add_child(atlas)
	atlas.popup_centered(Vector2i(700,580))

func _store_context() -> void:
	get_tree().set_meta(META,{"seed":seed_value,"x":world_x(),"z":world_z()})

func _enter_site() -> void:
	if enter_button.disabled: return
	_store_context()
	get_tree().set_meta(CITY_META,{"seed":seed_value,"rx":target_site["rx"],"rz":target_site["rz"],"architecture":target_site["architecture"],"height":target_site["height"]})
	get_tree().change_scene_to_file("res://scenes/expansion_dwarven_preview.tscn" if target_site["architecture"]=="dwarven" else CITY)

func _back() -> void:
	_store_context()
	get_tree().remove_meta(CITY_META)
	get_tree().change_scene_to_file(CITY)
