extends Node3D
## Isolated model inspection; no gameplay saves are loaded.
const IDS := ["goblin-king", "goblin-grunt", "goblin-bomber", "goblin-shaman", "goblin-drummer", "goblin-archer", "goblin-scout", "wolf-rider", "siege-cyclops"]
var actors: Array[Node3D] = []
var players: Array[AnimationPlayer] = []
var selected := 0
var clips: OptionButton
var label: Label
var camera: Camera3D
var focused := false

func _ready() -> void:
	var world := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("#354955")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("#d9e0e8")
	env.ambient_light_energy = 0.85
	world.environment = env
	add_child(world)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-55, -30, 0)
	add_child(sun)
	var floor := MeshInstance3D.new()
	var slab := BoxMesh.new()
	slab.size = Vector3(25, 0.2, 12)
	floor.mesh = slab
	floor.position = Vector3(0,-0.15,0)
	add_child(floor)
	for i in IDS.size():
		var scene := load("res://assets/third_party/yair_goblin_faction/%s.bbmodel" % IDS[i]) as PackedScene
		var actor := scene.instantiate() as Node3D
		actor.rotation.y = PI
		actor.position = Vector3((i % 5 - 2) * 4.5, 0, (i / 5) * 5.0 - 2.5)
		add_child(actor)
		actors.append(actor)
		var player := _find_player(actor)
		players.append(player)
		if player != null and player.has_animation("idle"): player.play("idle")
	camera = Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = 23
	camera.position = Vector3(0,14,23)
	add_child(camera)
	camera.look_at(Vector3(0,2,0), Vector3.UP)
	camera.current = true
	_ui()
	_select(0)

func _find_player(node: Node) -> AnimationPlayer:
	if node is AnimationPlayer: return node
	for child in node.get_children():
		var player := _find_player(child)
		if player != null: return player
	return null

func _ui() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	var panel := PanelContainer.new()
	panel.position = Vector2(12,12)
	layer.add_child(panel)
	var box := VBoxContainer.new()
	panel.add_child(box)
	label = Label.new()
	label.text = "Goblin Faction Model Showcase"
	box.add_child(label)
	var actors_menu := OptionButton.new()
	for id in IDS: actors_menu.add_item(id.capitalize())
	actors_menu.item_selected.connect(_select)
	box.add_child(actors_menu)
	clips = OptionButton.new()
	clips.item_selected.connect(_play)
	box.add_child(clips)
	var restart := Button.new()
	restart.text = "Play / restart animation"
	restart.pressed.connect(func(): _play(clips.selected))
	box.add_child(restart)
	var rotate := Button.new()
	rotate.text = "Rotate selected 90 degrees"
	rotate.pressed.connect(func(): actors[selected].rotate_y(PI/2.0))
	box.add_child(rotate)
	var focus := Button.new()
	focus.text = "Toggle close view"
	focus.pressed.connect(func(): focused = not focused; _update_camera())
	box.add_child(focus)
	var credits := Label.new()
	credits.text = "Models: @yair / Blockbench Workshop · CC BY 4.0"
	box.add_child(credits)

func _select(index: int) -> void:
	selected = index
	if focused: _update_camera()
	label.text = "Inspect: " + IDS[index].capitalize()
	clips.clear()
	for name in players[index].get_animation_list():
		if name != "RESET": clips.add_item(name)
	for i in clips.item_count:
		if clips.get_item_text(i) == "idle":
			clips.select(i)
			break

func _play(index: int) -> void:
	if index >= 0: players[selected].play(clips.get_item_text(index))

func _update_camera() -> void:
	for i in actors.size(): actors[i].visible = not focused or i == selected
	var target := actors[selected].position + Vector3(0,1.4,0) if focused else Vector3(0,2,0)
	camera.size = 6.0 if focused else 23.0
	camera.position = target + (Vector3(0,2,7) if focused else Vector3(0,12,23))
	camera.look_at(target,Vector3.UP)
