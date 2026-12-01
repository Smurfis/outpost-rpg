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

# Connectivity is inferred from explored floor samples, not undiscovered
# terrain. Never connect two stacked floors just because X/Z match.
const FOCUS_LIMIT := 6000
const CARDINALS := [Vector3i.LEFT,Vector3i.RIGHT,Vector3i.FORWARD,Vector3i.BACK]

static func is_underground(value: int) -> bool:
	return value>=EXPLORE.UNDERGROUND

static func nearby_tunnel(known: Dictionary, point: Vector3i, radius: int=4) -> Variant:
	var nearest: Variant=null
	var best:=999999
	for z in range(-radius,radius+1):
		for x in range(-radius,radius+1):
			for y in range(-radius,radius+1):
				var distance:=absi(x)+absi(y)+absi(z)
				if distance>radius or distance>=best:
					continue
				var cell:=point+Vector3i(x,y,z)
				if is_underground(int(known.get(cell,0))):
					nearest=cell
					best=distance
	return nearest

static func tunnel_component(known: Dictionary, seed: Vector3i) -> Dictionary:
	var result: Dictionary={}
	if not is_underground(int(known.get(seed,0))):
		return result
	var queue: Array[Vector3i]=[seed]
	result[seed]=known[seed]
	var cursor:=0
	while cursor<queue.size() and result.size()<FOCUS_LIMIT:
		var cell: Vector3i=queue[cursor]
		cursor+=1
		for direction in CARDINALS:
			for rise in [0,-1,1]:
				var next: Vector3i=cell+direction+Vector3i.UP*rise
				if result.has(next) or not is_underground(int(known.get(next,0))):
					continue
				result[next]=known[next]
				queue.append(next)
				if result.size()>=FOCUS_LIMIT:
					return result
	return result

static func xray_tiles(local: Dictionary, tunnel: Dictionary, ceiling: int, overview: bool) -> Dictionary:
	var result: Dictionary={}
	for cell in local:
		var value: int=local[cell]
		# Surrounding surface follows the clipping plane; other discovered
		# tunnels remain as context, even when below the selected elevation.
		if overview or is_underground(value) or cell.y<=ceiling:
			result[cell]=value
	# Selected component ignores ceiling and local depth window. It can
	# extend outside the viewport's normal sampling radius.
	for cell in tunnel:
		result[cell]=tunnel[cell]
	return result

# Surface players must not automatically select caves below them.
# If a ramp shifts the sampled floor cell by one, allow only the same
# column and one-cell vertical tolerance, never a neighboring cave.
static func current_tunnel(known: Dictionary, floor_cell: Vector3i, underground: bool) -> Variant:
	if not underground:
		return null
	for offset in [0,-1,1]:
		var cell: Vector3i=floor_cell+Vector3i.UP*int(offset)
		if is_underground(int(known.get(cell,0))):
			return cell
	return null
