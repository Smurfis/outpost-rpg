extends Node3D
## Prototype component: attaches to a living guardian with hp/max_hp/alive.
## Detection uses an Area3D, so pulses never scan the entire world.
const STAMP := &"goblin_healing_physics_frame"
@export var radius := 5.0
@export var vertical_tolerance := 1.25
@export var interval := 3.0
@export var heal_fraction := 0.05
var owner_actor: CharacterBody3D
var area: Area3D
var indicator: MeshInstance3D
var elapsed := 0.0

func setup(actor: CharacterBody3D) -> void:
	owner_actor = actor

func _ready() -> void:
	area = Area3D.new()
	area.collision_layer = 0
	area.collision_mask = 2
	area.monitoring = true
	var shape := CollisionShape3D.new()
	var cylinder := CylinderShape3D.new()
	cylinder.radius = radius
	cylinder.height = vertical_tolerance * 2.0
	shape.shape = cylinder
	area.add_child(shape)
	add_child(area)
	indicator = MeshInstance3D.new()
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius
	mesh.bottom_radius = radius
	mesh.height = 0.025
	indicator.mesh = mesh
	indicator.position.y = 0.035
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.15,0.9,0.3,0.18)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	indicator.material_override = mat
	add_child(indicator)

func _physics_process(delta: float) -> void:
	if not is_instance_valid(owner_actor) or not owner_actor.alive:
		queue_free()
		return
	elapsed += delta
	if elapsed < interval: return
	elapsed = fmod(elapsed, interval)
	pulse(area.get_overlapping_bodies(), Engine.get_physics_frames())

## 'frame' prevents two drummers healing the same ally in one physics step.
func pulse(candidates: Array, frame: int) -> int:
	if not is_instance_valid(owner_actor) or not owner_actor.alive: return 0
	var healed := 0
	for ally in candidates:
		if not is_instance_valid(ally) or ally == owner_actor or not ally.is_in_group("goblin_allies"): continue
		if not ally.alive or ally.hp <= 0.0 or ally.hp >= ally.max_hp: continue
		var offset: Vector3 = ally.global_position - owner_actor.global_position
		if absf(offset.y) > vertical_tolerance or Vector2(offset.x,offset.z).length_squared() > radius*radius: continue
		if ally.get_meta(STAMP, -1) == frame: continue
		ally.hp = minf(ally.max_hp, ally.hp + ally.max_hp * heal_fraction)
		ally.set_meta(STAMP, frame)
		healed += 1
	return healed
