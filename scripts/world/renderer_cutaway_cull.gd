extends RefCounted
## A deliberately narrow proof: every position in the transformed mesh AABB
## is above the existing shader's unconditional global-Y discard plane.
## This is NOT a tunnel connectivity/frustum or arbitrary occlusion proof.
const MARGIN:=0.002

static func fully_above(bounds: AABB,transform: Transform3D,plane: float) -> bool:
	if not bounds.position.is_finite() or not bounds.size.is_finite() or not transform.is_finite() or not is_finite(plane): return false
	if bounds.size.x<0 or bounds.size.y<0 or bounds.size.z<0: return false
	var world_bounds:=transform*bounds
	return world_bounds.position.y>plane+MARGIN
