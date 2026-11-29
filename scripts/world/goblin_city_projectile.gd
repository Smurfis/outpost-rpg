extends Node3D
const PIXEL_FEEDBACK = preload("res://scripts/vfx/pixel_feedback.gd")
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
var rock := false
var impact_id := ""
var terrain_impact: Callable
var aim := Vector3.INF
var launch := Vector3.ZERO
var elapsed := 0.0
var flight_time := 1.0
var landing_warning: MeshInstance3D

func configure(shooter: CharacterBody3D, hero: CharacterBody3D, kind: String, amount: float, segment_ready: Callable, aim_point: Vector3 = Vector3.INF, id: String = "", impact_fn: Callable = Callable()) -> bool:
	if is_inside_tree() or not is_instance_valid(shooter) or not is_instance_valid(hero) or not segment_ready.is_valid(): return false
	if kind not in ["arrow","magic","boulder"] or not is_finite(amount) or amount <= 0.0: return false
	source = weakref(shooter)
	target = weakref(hero)
	damage = amount
	ready_segment = segment_ready
	rock = kind == "boulder"
	impact_id = id
	terrain_impact = impact_fn
	if rock and (not aim_point.is_finite() or id.is_empty()): return false
	speed = 14.0 if kind == "arrow" else 9.0
	var origin := shooter.global_position+Vector3.UP*(1.9 if rock else 0.9)
	var destination := (aim_point+Vector3.UP*(0.05 if rock else 0.8)) if aim_point.is_finite() else hero.global_position+Vector3.UP*0.8
	launch = origin
	aim = destination
	flight_time = clampf(origin.distance_to(destination)/8.0,0.45,1.5)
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
	elif rock:
		var stone := BoxMesh.new()
		stone.size = Vector3(0.65,0.65,0.65)
		mesh.mesh = stone
		mat.albedo_color = Color("#786c60")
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
	if rock:
		# Keep the locked red target circle visible during projectile flight.
		# If an obstruction intercepts the rock, the circle disappears on impact.
		landing_warning = MeshInstance3D.new()
		var disk := CylinderMesh.new()
		disk.top_radius = 3.0
		disk.bottom_radius = 3.0
		disk.height = 0.025
		landing_warning.mesh = disk
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color(1.0,0.15,0.08,0.4)
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		landing_warning.material_override = mat
		landing_warning.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(landing_warning)
		landing_warning.top_level = true
		landing_warning.global_transform = Transform3D(Basis.IDENTITY,aim)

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
	if rock:
		elapsed = minf(flight_time,elapsed+delta)
		var t := elapsed/flight_time
		to = launch.lerp(aim,t)+Vector3.UP*(4.0*t*(1.0-t)*2.0)
	if not bool(ready_segment.call(from,to)):
		_finish()
		return
	var query := PhysicsRayQueryParameters3D.create(from,to,1,[shooter.get_rid()])
	query.hit_from_inside = true
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	if not hit.is_empty():
		# A wall or any other layer-1 body intercepts; never damage through it.
		if rock:
			_rock_impact(hit.position,hero,shooter,hit.normal.y>0.5 or hit.get("collider")==hero)
		elif hit.get("collider") == hero: hero.take_hit(damage,shooter.global_position)
		_finish()
		return
	global_position = to
	if rock and elapsed >= flight_time:
		# Confirm actual supporting terrain, never excavate empty air.
		var floor_query := PhysicsRayQueryParameters3D.create(to+Vector3.UP*0.15,to-Vector3.UP*0.4,1,[shooter.get_rid(),hero.get_rid()])
		if bool(ready_segment.call(to+Vector3.UP*0.15,to-Vector3.UP*0.4)):
			var floor_hit := get_world_3d().direct_space_state.intersect_ray(floor_query)
			if not floor_hit.is_empty() and floor_hit.normal.y > 0.5: _rock_impact(floor_hit.position,hero,shooter,true)
		_finish()

func _finish() -> void:
	if is_instance_valid(landing_warning): landing_warning.visible = false
	spent = true
	set_physics_process(false)
	queue_free()

func _rock_impact(at: Vector3, hero: CharacterBody3D, shooter: CharacterBody3D, ground_candidate: bool) -> void:
	# Resolve at actual collision, not the original target. Ground destruction
	# authority checks eligible top surfaces; wall impacts cannot dig walls.
	var offset := hero.global_position-at
	if absf(offset.y)<=1.25 and Vector2(offset.x,offset.z).length()<=3.0:
		var from := at+Vector3.UP*0.6
		var to := hero.global_position+Vector3.UP*0.8
		if bool(ready_segment.call(from,to)):
			var query := PhysicsRayQueryParameters3D.create(from,to,1,[shooter.get_rid()])
			var hit := get_world_3d().direct_space_state.intersect_ray(query)
			if hit.is_empty() or hit.get("collider")==hero: hero.take_hit(damage,at)
	PIXEL_FEEDBACK.emit_feedback(get_parent() as Node3D,at,0.0,Color("#ac896b"),false)
	if not ground_candidate or not terrain_impact.is_valid(): return
	# A body hit can excavate its supporting floor, never a wall or mid-air point.
	var from := at+Vector3.UP*0.15
	var to := at-Vector3.UP*2.0
	if not bool(ready_segment.call(from,to)): return
	var floor_ray := PhysicsRayQueryParameters3D.create(from,to,1,[shooter.get_rid(),hero.get_rid()])
	var floor_hit := get_world_3d().direct_space_state.intersect_ray(floor_ray)
	if not floor_hit.is_empty() and floor_hit.normal.y>0.5:
		terrain_impact.call(impact_id,floor_hit.position,3.0,1,20.0)
