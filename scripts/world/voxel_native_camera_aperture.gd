extends RefCounted
## Gameplay camera only. The expanded map has its own read-only relief model.
## Project parallel camera rays onto a plane above the player's head. A ray
## within the aperture disc loses its overburden; neighboring rays retain it.
const ENTRY_RADIUS := 8.0
const CITY_RADIUS := 13.0
const MIN_DOWN := 0.0001

static func plane_point(point: Vector3, direction: Vector3, height: float) -> Vector2:
	if direction.y >= -MIN_DOWN:
		return Vector2(point.x,point.z)
	var at := point + direction*((height-point.y)/direction.y)
	return Vector2(at.x,at.z)

static func in_aperture(point: Vector3,direction: Vector3,height: float,center: Vector2,radius: float) -> bool:
	return direction.y < -MIN_DOWN and plane_point(point,direction,height).distance_squared_to(center)<=radius*radius

static func hides(point: Vector3,enabled: bool,local: bool,direction: Vector3,height: float,center: Vector2,radius: float) -> bool:
	return enabled and point.y>height and (not local or in_aperture(point,direction,height,center,radius))

static func pick_origin(origin: Vector3,direction: Vector3,enabled: bool,local: bool,height: float,center: Vector2,radius: float) -> Vector3:
	if direction.y>=-MIN_DOWN or not hides(origin,enabled,local,direction,height,center,radius):
		return origin
	return origin+direction*((height-origin.y)/direction.y+0.003)
