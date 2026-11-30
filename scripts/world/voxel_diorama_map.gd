extends RefCounted
## Read-only explored relief model. Never calls terrain generation.
const EXPLORE = preload("res://scripts/world/voxel_exploration_map.gd")
const CATALOG = preload("res://scripts/world/voxel_block_catalog.gd")
const MAX_TILES := 6000
const WINDOW_RADIUS := 64
const DEPTH_WINDOW := 12

static func snapshot(committed: Dictionary, pending: Dictionary) -> Dictionary:
	var result := committed.duplicate()
	for cell in pending:
		if pending[cell]==0:
			result.erase(cell)
		else:
			result[cell]=pending[cell]
	return result

static func local_tiles(known: Dictionary, focus: Vector2) -> Dictionary:
	var result := {}
	var candidates: Array[Vector3i] = []
	for cell in known:
		if absi(cell.x-floori(focus.x))<=WINDOW_RADIUS and absi(cell.z-floori(focus.y))<=WINDOW_RADIUS:
			candidates.append(cell)
	if candidates.size()>MAX_TILES:
		candidates.sort_custom(func(a:Vector3i,b:Vector3i)->bool:
			return Vector2(a.x,a.z).distance_squared_to(focus)<Vector2(b.x,b.z).distance_squared_to(focus))
	for i in range(mini(candidates.size(),MAX_TILES)):
		result[candidates[i]]=known[candidates[i]]
	return result

static func levels(known: Dictionary) -> Array[int]:
	var found := {}
	for cell in known:
		found[cell.y]=true
	var result: Array[int]=[]
	for y in found:
		result.append(y)
	result.sort()
	result.reverse()
	return result

static func visible_tiles(known: Dictionary, ceiling: int, overview: bool) -> Dictionary:
	var result := {}
	for cell in known:
		if overview or (cell.y<=ceiling and cell.y>=ceiling-DEPTH_WINDOW):
			result[cell]=known[cell]
	return result

static func project(point: Vector3, focus: Vector3, yaw: int, scale_px: float) -> Vector2:
	var relative := point-focus
	var xz := Vector2(relative.x,relative.z).rotated(float(yaw)*PI*0.5)
	return Vector2((xz.x-xz.y)*0.8660254,(xz.x+xz.y)*0.5-relative.y*0.90)*scale_px

static func depth_key(point: Vector3,yaw: int) -> float:
	var xz := Vector2(point.x,point.z).rotated(float(yaw)*PI*0.5)
	return xz.x+xz.y+point.y*0.8

static func surface_corners(cell: Vector3i, value: int) -> PackedVector3Array:
	var id := value%EXPLORE.UNDERGROUND
	var points := PackedVector3Array()
	for corner in [Vector2(0,0),Vector2(1,0),Vector2(1,1),Vector2(0,1)]:
		points.append(Vector3(cell)+Vector3(corner.x,CATALOG.surface_height(id,corner.x,corner.y),corner.y))
	return points
