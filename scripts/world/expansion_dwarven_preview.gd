extends Node3D
## Isolated walkable route cutaway of the existing multilevel mountain plan.
## Uses local 3D positions; entering the city is a scene transition.
const Mountain = preload("res://scripts/world/skeletal_city_mountain_plan.gd")
const Builder = preload("res://scripts/world/expansion_chunk_mesh.gd")
const CITY_META := "expansion_city_context"
var plan: Dictionary
var route: Array[Vector3i] = []
var index := 0
var moving := false
var player: MeshInstance3D
var camera: Camera3D
var status: Label
var city_button: Button

func _ready() -> void:
	var context: Dictionary = get_tree().get_meta(CITY_META,{"seed":64012,"rx":0,"rz":0,"height":65,"architecture":"dwarven"})
	get_tree().set_meta(CITY_META,context)
	var digest := ("%d:%d:%d:dwarven" % [context["seed"],context["rx"],context["rz"]]).sha256_buffer()
	var site_seed: int = int(digest[0]) | (int(digest[1])<<8)
	plan = Mountain.new().generate(site_seed,Vector3i(0,maxi(43,int(context["height"])),0))
	for key in ["entrance_route","spiral_route","exit_route"]:
		for point: Vector3i in plan[key]:
			if route.is_empty() or route.back()!=point: route.append(point)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("#1b252b")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("#ced4de")
	env.ambient_light_energy = 0.85
	var environment := WorldEnvironment.new()
	environment.environment = env
	add_child(environment)
	var light := DirectionalLight3D.new()
	light.rotation_degrees = Vector3(-60,-30,0)
	add_child(light)
	var builder := Builder.new()
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for support: Vector3i in plan["supports"]:
		builder._box(st,Vector3(support),Vector3.ONE,Color("#776e66"))
	# Pillars mark the multi-level descent; no roofs hide the path.
	for i in range(0,route.size(),12):
		var p := Vector3(route[i])
		builder._box(st,p+Vector3(-0.45,0,-0.45),Vector3(0.3,3.0,0.3),Color("#a69c83"))
	var instance := MeshInstance3D.new()
	instance.mesh = st.commit()
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	instance.material_override = mat
	add_child(instance)
	player = MeshInstance3D.new()
	var body := BoxMesh.new()
	body.size = Vector3(0.7,1.4,0.7)
	player.mesh = body
	add_child(player)
	player.position = Vector3(route[0])+Vector3(0.5,0.7,0.5)
	camera = Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = 36.0
	camera.current = true
	add_child(camera)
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
	_button(row,"Descend / stop",func(): moving = not moving)
	_button(row,"Step",_step)
	city_button = _button(row,"Enter dwarven city",_enter_city)
	_button(row,"Return to world",_return_world)
	_update()
	print("DWARVEN DESCENT READY: ",route.size()," steps")

func _button(parent: HBoxContainer,label_text: String,action: Callable) -> Button:
	var button := Button.new()
	button.text = label_text
	button.custom_minimum_size = Vector2(120,52)
	button.pressed.connect(action)
	parent.add_child(button)
	return button

func _process(delta: float) -> void:
	var target := Vector3(route[index])+Vector3(0.5,0.7,0.5)
	player.position = player.position.move_toward(target,10.0*minf(delta,0.05))
	if player.position.distance_to(target)<0.01 and moving:
		index = mini(index+1,route.size()-1)
	_update()

func _update() -> void:
	camera.position = player.position+Vector3(34,38,34)
	camera.look_at(player.position,Vector3.UP)
	city_button.disabled = index != route.size()-1 or player.position.distance_to(Vector3(route.back())+Vector3(0.5,0.7,0.5))>0.1
	status.text = "Dwarven mountain cutaway | Step %d/%d | elevation %d" % [index+1,route.size(),route[index].y]

func _enter_city() -> void:
	if not city_button.disabled:
		get_tree().change_scene_to_file("res://scenes/terrain_city_lab.tscn")

func _return_world() -> void:
	get_tree().remove_meta(CITY_META)
	get_tree().change_scene_to_file("res://scenes/expansion_world_preview.tscn")

func _step() -> void:
	moving = false
	index = mini(index+1,route.size()-1)
