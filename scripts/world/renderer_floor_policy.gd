extends RefCounted
## Mirror the physical voxel shader, in world coordinates. The global
## ceiling slice still applies to every face; the lower foreground cut
## must never discard an upward-facing stair tread or raised floor.
const CEILING:=1.45
const FOREGROUND_OFFSET:=1.37
static func hides(point: Vector3,normal: Vector3,floor_y: float,focus: Vector2,direction: Vector2) -> bool:
	var plane:=floor_y+CEILING
	if point.y>plane: return true
	if normal.y>0.7: return false
	var offset:=Vector2(point.x,point.z)-focus
	return point.y>plane-FOREGROUND_OFFSET and offset.dot(direction)>=-0.18 and offset.dot(direction)<9.0 and absf(offset.cross(direction))<2.25
