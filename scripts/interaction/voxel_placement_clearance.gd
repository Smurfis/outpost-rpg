extends RefCounted
## Placement-only overlap for an upright capsule against a full voxel.
## Never use to relax movement, excavation, or falling-block safety.
static func capsule_overlaps_cell(cell: Vector3i, center: Vector3, radius: float, height: float) -> bool:
	var low := Vector3(cell)
	var high := low + Vector3.ONE
	var half_segment: float = maxf(0.0, height * 0.5 - radius)
	var dx: float = maxf(0.0, maxf(low.x - center.x, center.x - high.x))
	var dz: float = maxf(0.0, maxf(low.z - center.z, center.z - high.z))
	var dy: float = maxf(0.0, maxf(low.y - (center.y + half_segment), (center.y - half_segment) - high.y))
	# Face contact is allowed, but real penetration is not.
	var effective_radius: float = maxf(0.0, radius - 0.002)
	return dx * dx + dy * dy + dz * dz < effective_radius * effective_radius

static func actor_overlaps_cell(cell: Vector3i, actor: CharacterBody3D) -> bool:
	# Both Outpost controllers have an unscaled, upright capsule; one is
	# foot-origin and the other center-origin. Read the actual shape pose.
	if not is_instance_valid(actor):
		return true
	for child in actor.get_children():
		if child is CollisionShape3D and not child.disabled and child.shape is CapsuleShape3D:
			var capsule: CapsuleShape3D = child.shape as CapsuleShape3D
			# A yaw-rotated upright capsule is geometrically identical.
			var basis:Basis=child.global_basis
			if not basis.y.is_equal_approx(Vector3.UP) or not basis.is_equal_approx(basis.orthonormalized()):
				return true # Unknown shape transform: fail closed.
			return capsule_overlaps_cell(cell, child.global_position, capsule.radius, capsule.height)
	return true
