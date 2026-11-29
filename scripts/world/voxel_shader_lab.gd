extends Node3D
## Real city/terrain voxel meshes with matched camera and live material controls.
const Data = preload("res://scripts/world/expansion_terrain_data.gd")
const Terrain = preload("res://scripts/world/expansion_chunk_mesh.gd")
const City = preload("res://scripts/world/city_lab_mesher.gd")
const MaterialFactory = preload("res://scripts/world/voxel_block_material.gd")
const BIOMES := ["grassland","desert","mountains","snowy_highlands","forest","dense_forest","coast","tundra"]
const PRESETS := ["Baseline","Gradient only","AO only","Regional only","Combined"]
var data := Data.new(64012)
var builder := Terrain.new()
var material: ShaderMaterial = MaterialFactory.create(0.30)
var terrain_root: Node3D
var city_node: MeshInstance3D
var camera: Camera3D
var camera_angle := -45.0
var camera_size := 64.0
var center := Vector3(24,8,16)
var biome_index := 0
var origin := Vector2i.ZERO
var sliders: Dictionary = {}
var biome_sites: Dictionary = {}
var info: Label
var sun: DirectionalLight3D
var preset_option: OptionButton
var biome_option: OptionButton

func _ready() -> void:
	var environment := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("#9eb7c6")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("#d8e3ec")
	env.ambient_light_energy = 0.72
	environment.environment = env
	add_child(environment)
	sun = DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-55,-30,0)
	sun.light_energy = 1.0
	add_child(sun)
	terrain_root = Node3D.new()
	add_child(terrain_root)
	camera = Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.current = true
	add_child(camera)
	_ui()
	_find_sites()
	select_biome(0)
	set_preset(4)

func _find_sites() -> void:
	for z in range(-16384,16385,256):
		for x in range(-16384,16385,256):
			var sample := data.geography.sample(x,z)
			var biome: String = sample["biome"]
			if not biome_sites.has(biome) and int(sample["height"]) > Data.SEA+2:
				biome_sites[biome] = Vector2i(x,z)
			if biome_sites.size() >= BIOMES.size(): return

func select_biome(index: int) -> void:
	biome_index = clampi(index,0,BIOMES.size()-1)
	if biome_option != null: biome_option.select(biome_index)
	var biome: String = BIOMES[biome_index]
	origin = biome_sites.get(biome,Vector2i(0,0))
	for child in terrain_root.get_children(): child.queue_free()
	for cz in range(2):
		for cx in range(2):
			var node := MeshInstance3D.new()
			node.mesh = builder.build(data, data.geography.cell_at(origin.x,16)+cx, data.geography.cell_at(origin.y,16)+cz)
			node.material_override = material
			node.position = Vector3(cx*16,0,cz*16)
			terrain_root.add_child(node)
	_build_city()
	center = Vector3(16,float(data.column(origin.x+16,origin.y+16)["height"]),16)
	_update_camera()
	info.text = "%s | seed %d | X %d Z %d | GL Compatibility" % [biome,data.geography.world_seed,origin.x,origin.y]

func _build_city() -> void:
	if city_node != null:
		city_node.queue_free()
	var blocks: Dictionary = {}
	for z in range(8):
		for x in range(8):
			blocks[Vector3i(x,0,z)] = 2
			if x == 0 or x == 7 or z == 0 or z == 7:
				for y in range(1,4):
					if not (z == 0 and x in [3,4] and y < 3):
						blocks[Vector3i(x,y,z)] = 4 if (x in [0,7] and z in [0,7]) else 3
	for x in range(1,7):
		blocks[Vector3i(x,0,3)] = 1
	for z in range(1,7):
		blocks[Vector3i(3,0,z)] = 1
	# Concave/convex staircase and a separate sample cube expose AO behaviour.
	for x in range(3):
		for y in range(x+1): blocks[Vector3i(10+x,y,2)] = 2
	blocks[Vector3i(11,0,6)] = 2
	var mesher := City.new()
	mesher.set_architecture("dwarven" if BIOMES[biome_index] in ["mountains","snowy_highlands"] else "sandstone" if BIOMES[biome_index] == "desert" else "goblin")
	var sections := mesher.bucket(blocks)
	city_node = MeshInstance3D.new()
	city_node.mesh = mesher.build_mesh(mesher.rectangles(blocks,sections[Vector3i.ZERO],Vector3i.ZERO))
	city_node.material_override = material
	city_node.position = Vector3(20,float(data.column(origin.x+24,origin.y+12)["height"])-1.0,10)
	terrain_root.add_child(city_node)

func _update_camera() -> void:
	var radians := deg_to_rad(camera_angle)
	camera.position = center + Vector3(sin(radians)*52,48,cos(radians)*52)
	camera.look_at(center,Vector3.UP)
	camera.size = camera_size

func set_preset(index: int) -> void:
	if preset_option != null: preset_option.select(index)
	material.set_shader_parameter("visual_mode",clampi(index,0,4))
	if info != null: info.text = "%s | %s | seed %d | X %d Z %d" % [BIOMES[biome_index],PRESETS[index],data.geography.world_seed,origin.x,origin.y]

func _slider_changed(value: float,param: String) -> void:
	if param == "sun_azimuth":
		var angle := deg_to_rad(value)
		material.set_shader_parameter("sun_direction",Vector3(sin(angle)*0.55,0.8,cos(angle)*0.55))
		sun.rotation_degrees.y = value
	else:
		material.set_shader_parameter(param,value)
		if param == "lighting_strength": sun.light_energy = 1.0 + value * 0.4

func _rotate(degrees: float) -> void:
	camera_angle += degrees
	_update_camera()

func _zoom(amount: float) -> void:
	camera_size = clampf(camera_size+amount,24.0,100.0)
	_update_camera()

func _reset() -> void:
	for param in sliders:
		sliders[param].value = {"gradient_strength":0.30,"ao_strength":0.45,"color_variation":0.25,"grain_strength":0.008,"lighting_strength":0.16,"sun_azimuth":30.0}.get(param,0.0)
	material.set_shader_parameter("debug_view",0)
	set_preset(4)
	camera_angle = -45.0
	camera_size = 64.0
	_update_camera()

func _save_preset() -> void:
	var values: Dictionary = {"biome":BIOMES[biome_index],"visual_mode":material.get_shader_parameter("visual_mode"),"camera_angle":camera_angle,"camera_size":camera_size}
	for param in sliders: values[param] = sliders[param].value
	var file := FileAccess.open("user://voxel_shader_lab_preset.json",FileAccess.WRITE)
	if file != null:
		file.store_string(JSON.stringify(values,"\t"))
		file.close()

func _slider(box: VBoxContainer,label: String,param: String,maximum: float,value: float) -> void:
	var text_label := Label.new()
	text_label.text = label
	box.add_child(text_label)
	var slider := HSlider.new()
	slider.min_value = 0.0
	slider.max_value = maximum
	slider.step = 0.005
	slider.value = value
	slider.custom_minimum_size = Vector2(230,15)
	slider.value_changed.connect(_slider_changed.bind(param))
	box.add_child(slider)
	sliders[param] = slider

func _button(box: VBoxContainer,label: String,method: Callable) -> void:
	var button := Button.new()
	button.text = label
	button.pressed.connect(method)
	box.add_child(button)

func _ui() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	var panel := PanelContainer.new()
	panel.position = Vector2(12,12)
	panel.custom_minimum_size = Vector2(260,0)
	layer.add_child(panel)
	var box := VBoxContainer.new()
	panel.add_child(box)
	info = Label.new()
	box.add_child(info)
	var preset := OptionButton.new()
	preset_option = preset
	for name in PRESETS: preset.add_item(name)
	preset.item_selected.connect(set_preset)
	box.add_child(preset)
	preset.select(4)
	var biome := OptionButton.new()
	biome_option = biome
	for name in BIOMES: biome.add_item(name.capitalize())
	biome.item_selected.connect(select_biome)
	box.add_child(biome)
	_slider(box,"Face gradient","gradient_strength",0.6,0.30)
	_slider(box,"Contact shadow","ao_strength",0.9,0.45)
	_slider(box,"Palette variation","color_variation",0.5,0.25)
	_slider(box,"Grain","grain_strength",0.1,0.008)
	_slider(box,"Lighting tint","lighting_strength",0.5,0.16)
	_slider(box,"Sun direction","sun_azimuth",360.0,30.0)
	var debug := OptionButton.new()
	for name in ["Normal view","AO values","Face normals","Material profiles"]: debug.add_item(name)
	debug.item_selected.connect(func(index: int) -> void: material.set_shader_parameter("debug_view",index))
	box.add_child(debug)
	_button(box,"Rotate left",_rotate.bind(-90.0))
	_button(box,"Rotate right",_rotate.bind(90.0))
	_button(box,"Zoom in",_zoom.bind(-8.0))
	_button(box,"Zoom out",_zoom.bind(8.0))
	_button(box,"Reset",_reset)
	_button(box,"Save preset",_save_preset)

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP and event.pressed: _zoom(-4.0)
		if event.button_index == MOUSE_BUTTON_WHEEL_DOWN and event.pressed: _zoom(4.0)
