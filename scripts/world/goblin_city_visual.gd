extends Node3D
## Cosmetic city actor adapter. Does not own health, AI, collision, navigation,
## section retention or persistence. Only for idle/walking preview inhabitants.
## Do not attach to combat-controlled animation players.

const MODEL_DIR := "res://assets/third_party/yair_goblin_faction/"
const SLOT := "GoblinCityVisual"
const ROLE_MODELS := {
	"resident": "goblin-grunt",
	"workshop": "goblin-bomber",
	"storage": "goblin-grunt",
	"guard_post": "goblin-archer",
	"market": "goblin-grunt",
	"garden": "goblin-scout",
	"barracks": "goblin-grunt",
	"temple": "goblin-shaman",
	"plaza": "goblin-drummer",
	"gatehouse": "goblin-scout",
	"patrol": "goblin-grunt",
	"outdoor_patrol": "wolf-rider",
	"siege_encounter": "siege-cyclops",
}
# No King or Cyclops at ordinary interior markers. Those require explicit
# encounter placement and suitable navigation clearance.
var marker_id := ""
var model_id := ""
var model: Node3D
var animation: AnimationPlayer
var previous_position := Vector3.ZERO
var accumulated := 0.0
var motion_hold := 0.0
var originals: Array[Dictionary] = []

static func model_for_role(role: String) -> String:
	return str(ROLE_MODELS.get(role, ""))

static func attach(actor: Node3D, marker: Dictionary, placeholders: Array = [], provider: Callable = Callable()) -> Node3D:
	if not is_instance_valid(actor) or not actor.is_inside_tree(): return null
	var id: String = str(marker.get("id", ""))
	var choice := model_for_role(str(marker.get("role", "")))
	if id.is_empty() or choice.is_empty(): return null
	var existing := actor.get_node_or_null(SLOT)
	if existing != null:
		if existing is Node3D and existing.get_script() == load("res://scripts/world/goblin_city_visual.gd") and existing.get("marker_id") == id and existing.get("model_id") == choice:
			return existing
		return null
	var path := MODEL_DIR + choice + ".bbmodel"
	var packed: PackedScene = (provider.call(path) if provider.is_valid() else ResourceLoader.load(path)) as PackedScene
	if packed == null: return null
	var instance: Node = packed.instantiate()
	if not instance is Node3D:
		instance.free()
		return null
	var player := _find_player(instance)
	if player == null or not player.has_animation("idle") or not player.has_animation("walk"):
		instance.free()
		return null
	var view: Node3D = load("res://scripts/world/goblin_city_visual.gd").new()
	view.name = SLOT
	view.set("marker_id", id)
	view.set("model_id", choice)
	view.set("model", instance)
	view.set("animation", player)
	view.add_child(instance)
	actor.add_child(view)
	# Hide only explicit cosmetic placeholders supplied by the owner. Do not
	# remove any actor child or alter the capsule, transform, groups or save ID.
	var seen := {}
	for candidate in placeholders:
		if candidate is MeshInstance3D and candidate.get_parent() == actor and not seen.has(candidate):
			seen[candidate] = true
			view.get("originals").append({"node": weakref(candidate), "visible": candidate.visible})
			candidate.visible = false
	return view

static func _find_player(node: Node) -> AnimationPlayer:
	if node is AnimationPlayer: return node
	for child in node.get_children():
		var result := _find_player(child)
		if result != null: return result
	return null

func _ready() -> void:
	previous_position = global_position
	animation.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	animation.play("idle")
	animation.advance(0.0)

func _process(delta: float) -> void:
	if not is_instance_valid(animation): return
	var displacement := global_position - previous_position
	previous_position = global_position
	displacement.y = 0.0
	var moved := delta > 0.0 and displacement.length_squared() > pow(0.05 * delta, 2)
	# Physics and render clocks differ. Brief hysteresis avoids restarting a
	# walk clip every render frame without a physics step.
	motion_hold = 0.12 if moved else maxf(0.0, motion_hold - delta)
	if moved:
		var local_direction := global_transform.basis.inverse() * displacement.normalized()
		model.rotation.y = atan2(-local_direction.x, -local_direction.z)
	var clip := "walk" if motion_hold > 0.0 else "idle"
	if animation.current_animation != clip:
		animation.play(clip, 0.1)
	var camera := get_viewport().get_camera_3d()
	var interval := 0.0
	if camera != null:
		# Conservative point-based cosmetic pause at distance, not a gameplay
		# visibility/aggro decision. Near actors always animate.
		var distance := camera.global_position.distance_to(global_position)
		if distance > 35.0 and not camera.is_position_in_frustum(global_position + Vector3.UP):
			accumulated = 0.0
			return
		if distance > 75.0: interval = 0.2
		elif distance > 35.0: interval = 1.0 / 15.0
	accumulated += delta
	if accumulated >= interval:
		animation.advance(minf(accumulated, 0.25))
		accumulated = 0.0

func _exit_tree() -> void:
	for record in originals:
		var original: Variant = (record.node as WeakRef).get_ref()
		if is_instance_valid(original): original.visible = bool(record.visible)
