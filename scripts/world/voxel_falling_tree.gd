extends RigidBody3D
## Short-lived visual/physics representation. The ledger owns all resources.
const CATALOG = preload("res://scripts/world/voxel_block_catalog.gd")
var age := 0.0
var sequence := 0

func configure(record: Dictionary) -> void:
	sequence = int(record.seq)
	var origin := Vector3(record.cell) + Vector3.ONE * 0.5
	var logs: Array[Vector3] = []
	var leaves: Array[Vector3] = []
	for entry in record.cells:
		var point := Vector3(entry.cell) + Vector3.ONE * 0.5 - origin
		if entry.id == CATALOG.LOG:
			logs.append(point)
		else:
			leaves.append(point)
	_add_mesh(logs,CATALOG.LOG)
	_add_mesh(leaves,CATALOG.LEAVES)
	# One compound proxy for the trunk. The canopy is visual to keep the
	# body affordable and avoid colliding with the player's capsule.
	var height := 0.0
	for p in logs:
		height = maxf(height,p.y)
	var collider := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(0.84,height+0.9,0.84)
	collider.shape = shape
	collider.position.y = height*0.5
	add_child(collider)
	mass = maxf(2.0,float(logs.size())*1.8)
	collision_layer = 0
	collision_mask = 1
	continuous_cd = true
	angular_damp = 0.3
	linear_damp = 0.2
	var material := PhysicsMaterial.new()
	material.friction = 0.8
	material.bounce = 0.1
	physics_material_override = material

func _add_mesh(points: Array[Vector3], id: int) -> void:
	if points.is_empty():
		return
	var cube := BoxMesh.new()
	cube.size = Vector3.ONE
	var material := StandardMaterial3D.new()
	material.albedo_color = CATALOG.tint(id)
	cube.material = material
	var batch := MultiMesh.new()
	batch.transform_format = MultiMesh.TRANSFORM_3D
	batch.mesh = cube
	batch.instance_count = points.size()
	for i in range(points.size()):
		batch.set_instance_transform(i,Transform3D(Basis.IDENTITY,points[i]))
	var visual := MultiMeshInstance3D.new()
	visual.multimesh = batch
	add_child(visual)

func topple(direction: Vector3) -> void:
	var away := Vector3(direction.x,0,direction.z).normalized()
	if away.length_squared() < 0.01:
		away = Vector3.RIGHT
	apply_central_impulse((away * 0.6 + Vector3.UP * 0.15) * mass)
	angular_velocity = Vector3.UP.cross(away) * 1.35

func _physics_process(delta: float) -> void:
	age += delta
