extends Node3D
## Prototype swept projectile; calls the player's existing damage authority.
## Owner supplies a segment-readiness callback; absent terrain cancels shots.
## Never changes terrain or reserves sections. No homing, no multi-hit.
var source: WeakRef
var target: WeakRef
var direction := Vector3.ZERO
var damage := 0.0
var speed := 12.0
var remaining := 2.0
var ready_segment: Callable
var spent := false

func configure(shooter: CharacterBody3D, hero: CharacterBody3D, kind: String, amount: float, segment_ready: Callable) -> bool:
	if is_inside_tree() or not is_instance_valid(shooter) or not is_instance_valid(hero) or not segment_ready.is_valid(): return false
	if kind not in ["arrow","magic"] or not is_finite(amount) or amount <= 0.0: return false
	source = weakref(shooter)
	target = weakref(hero)
	damage = amount
	ready_segment = segment_ready
	speed = 14.0 if kind == "arrow" else 9.0
	var origin := shooter.global_position+Vector3.UP*0.9
	var destination := hero.global_position+Vector3.UP*0.8
	direction = (destination-origin).normalized()
	if direction.is_zero_approx(): return false
	# Owner must parent under an identity-transform projectile root or set
	# global_position after adding this node.
	position = origin
	var mesh := MeshInstance3D.new()
	var mat := StandardMaterial3D.new()
	if kind == "arrow":
		var shaft := BoxMesh.new()
		shaft.size = Vector3(0.045,0.045,0.4)
		mesh.mesh = shaft
		mat.albedo_color = Color("#ad8856")
	else:
		var orb := SphereMesh.new()
		orb.radius = 0.13
		orb.height = 0.26
		mesh.mesh = orb
		mat.albedo_color = Color("#b376ef")
		mat.emission_enabled = true
		mat.emission = Color("#7844c6")
	mesh.material_override = mat
	add_child(mesh)
	return true

func _ready() -> void:
	if absf(direction.dot(Vector3.UP)) < 0.99: look_at(global_position+direction,Vector3.UP)

func _physics_process(delta: float) -> void:
	if spent: return
	var shooter: Variant = source.get_ref()
	var hero: Variant = target.get_ref()
	if not is_instance_valid(shooter) or not is_instance_valid(hero):
		_finish()
		return
	remaining -= delta
	if remaining <= 0.0:
		_finish()
		return
	var from := global_position
	var to := from+direction*speed*delta
	if not bool(ready_segment.call(from,to)):
		_finish()
		return
	var query := PhysicsRayQueryParameters3D.create(from,to,1,[shooter.get_rid()])
	query.hit_from_inside = true
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	if not hit.is_empty():
		# A wall or any other layer-1 body intercepts; never damage through it.
		if hit.get("collider") == hero: hero.take_hit(damage,shooter.global_position)
		_finish()
		return
	global_position = to

func _finish() -> void:
	spent = true
	set_physics_process(false)
	queue_free()
