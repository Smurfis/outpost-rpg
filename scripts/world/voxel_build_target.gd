extends RefCounted
## Pure grid math for the cube-only native voxel playtest.
static func feet_cell(center: Vector3, half_height: float = 0.75) -> Vector3i:
	return Vector3i((center - Vector3.UP * (half_height - 0.06)).floor())

static func plane_cell(origin: Vector3, direction: Vector3, y: float, cell_y: int, max_distance: float) -> Dictionary:
	if absf(direction.y) < 0.0001:
		return {}
	var t := (y - origin.y) / direction.y
	if t < 0.0 or t > max_distance:
		return {}
	var point := origin + direction * t
	return {"cell": Vector3i(floori(point.x), cell_y, floori(point.z)), "distance": t}

static func cardinal_neighbor(a: Vector3i, b: Vector3i) -> bool:
	return a.y == b.y and absi(a.x - b.x) + absi(a.z - b.z) == 1

static func bridge_cell(origin: Vector3, direction: Vector3, support: Vector3i, max_distance: float) -> Dictionary:
	var hit := plane_cell(origin, direction, float(support.y + 1), support.y, max_distance)
	if hit.is_empty() or not cardinal_neighbor(hit.cell, support):
		return {}
	return hit

## Continuous bridge requests are cardinal and remain on the supporting
## voxel's exact Y. The caller supplies a camera-relative world direction.
static func forward_cell(support:Vector3i,direction:Vector3)->Dictionary:
	if Vector2(direction.x,direction.z).length_squared()<0.04:
		return {}
	var offset:=Vector3i.ZERO
	if absf(direction.x)>=absf(direction.z):
		offset.x=1 if direction.x>0.0 else -1
	else:
		offset.z=1 if direction.z>0.0 else -1
	return {"cell":support+offset,"offset":offset}


## A physical face selects exactly one cell and its cardinal neighbour.
## This also handles a lowered top surface (e.g. a 0.9-high path).
## The caller remains responsible for occupancy, reach and ownership.
static func from_face(point: Vector3, normal: Vector3) -> Dictionary:
	if not point.is_finite() or not normal.is_finite() or normal.length_squared()<0.5:
		return {}
	var n := normal.abs()
	var offset := Vector3i.ZERO
	if n.y>=n.x and n.y>=n.z:
		offset=Vector3i.UP if normal.y>0.0 else Vector3i.DOWN
	elif n.x>=n.z:
		offset=Vector3i.RIGHT if normal.x>0.0 else Vector3i.LEFT
	else:
		offset=Vector3i.BACK if normal.z>0.0 else Vector3i.FORWARD
	var cell := Vector3i((point-Vector3(offset)*0.05).floor())
	return {"cell":cell,"adjacent":cell+offset,"offset":offset}
