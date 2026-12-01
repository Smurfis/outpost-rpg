extends RefCounted
## Conservative bounding-sphere frustum test. No terrain ray per monster.
## The render mirror can sleep outside the frustum while authoritative
## combat, movement, warning effects and collision remain active.
static func intersects(planes: Array[Plane],inside: Vector3,center: Vector3,radius: float) -> bool:
	for plane: Plane in planes:
		var side:=1.0 if plane.distance_to(inside)<=0.0 else -1.0
		if side*plane.distance_to(center)>radius:
			return false
	return true
