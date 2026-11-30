extends RigidBody3D
## Presentation of a journal-owned ore drop. The body never grants inventory.
## It is recreated from the durable extraction anchor after a restart.
const CATALOG = preload("res://scripts/world/voxel_block_catalog.gd")
var drop_id := -1
var ore_id := 0
var age := 0.0
var amount := 1

func configure(key: int, material: int, quantity: int = 1) -> void:
	amount = quantity
	drop_id = key
	ore_id = material
	mass = 0.35
	collision_layer = 0
	collision_mask = 1
	continuous_cd = true
	can_sleep = true
	linear_damp = 0.55
	angular_damp = 1.2
	var physics := PhysicsMaterial.new()
	physics.bounce = 0.28
	physics.friction = 0.8
	physics_material_override = physics
	var collision := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(0.32, 0.32, 0.32)
	collision.shape = shape
	add_child(collision)
	var tint := StandardMaterial3D.new()
	tint.albedo_color = CATALOG.tint(ore_id)
	tint.roughness = 0.85
	for i in range(3):
		var mesh := MeshInstance3D.new()
		var cube := BoxMesh.new()
		cube.size = Vector3.ONE * (0.23 if i == 0 else 0.16)
		mesh.mesh = cube
		mesh.material_override = tint
		mesh.position = [Vector3.ZERO, Vector3(0.09, 0.09, 0.05), Vector3(-0.09, -0.06, 0.08)][i]
		mesh.rotation = Vector3(0.15 * i, 0.24 * i, 0.11 * i)
		if material == CATALOG.WOOD:
			cube.size = Vector3(0.16, 0.42, 0.16)
			mesh.rotation.z += PI * 0.5
		add_child(mesh)

func launch(direction: Vector3) -> void:
	apply_central_impulse((direction * 0.95 + Vector3.UP * 1.45) * mass)
	apply_torque_impulse(Vector3(0.04, 0.07, 0.025))

func _physics_process(delta: float) -> void:
	age += delta
