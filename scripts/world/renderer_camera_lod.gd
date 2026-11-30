extends RefCounted
## Conservative visual-only LOD planning for the locked orthographic view.
## Current terrain profiles' field functions are bounded in [0,1].
## Their maximum combined terrain height is <170; trees add <5 units.
## Water and skirts remain above -4. These deliberately wider bounds
## include all current natural proxy geometry, not edited/site terrain.
const TILE:=16
const MIN_Y:=-8.0
const MAX_Y:=192.0
const PREWARM:=16.0
const RETAIN:=24.0

static func column_bounds(cell: Vector2i) -> AABB:
	return AABB(Vector3(cell.x*TILE-1,MIN_Y,cell.y*TILE-1),Vector3(TILE+2,MAX_Y-MIN_Y,TILE+2))

## Interior-point orientation makes this independent of plane sign
## conventions. Return an empty array on malformed/unsupported cameras.
static func planes_for(camera: Camera3D) -> Array[Plane]:
	if not is_instance_valid(camera) or not camera.is_inside_tree() or camera.projection!=Camera3D.PROJECTION_ORTHOGONAL: return []
	if not is_finite(camera.size) or camera.size<=0.0 or camera.far<=camera.near: return []
	var size:=camera.get_viewport().get_visible_rect().size
	if size.x<=0 or size.y<=0: return []
	var interior:=camera.project_position(size*0.5,(camera.near+camera.far)*0.5)
	if not interior.is_finite(): return []
	var planes: Array[Plane]=camera.get_frustum()
	if planes.size()!=6: return []
	for i in planes.size():
		var p:=planes[i]
		if not p.normal.is_finite() or not is_finite(p.d) or p.normal.length_squared()<0.99: return []
		if p.distance_to(interior)>0.0: planes[i]=Plane(-p.normal,-p.d)
	return planes

## Reject only if the ENTIRE broad column is outside one expanded plane.
## This is deliberately not a test of the column centre or ground height.
static func intersects(bounds: AABB,planes: Array[Plane],margin: float) -> bool:
	for p in planes:
		var support:=bounds.position
		if p.normal.x<0: support.x+=bounds.size.x
		if p.normal.y<0: support.y+=bounds.size.y
		if p.normal.z<0: support.z+=bounds.size.z
		if p.distance_to(support)>margin: return false
	return true

static func filter(candidates: Dictionary,camera: Camera3D,previous: Dictionary) -> Dictionary:
	var planes:=planes_for(camera)
	if planes.is_empty(): return candidates
	var result: Dictionary={}
	for cell: Vector2i in candidates:
		if intersects(column_bounds(cell),planes,RETAIN if previous.has(cell) else PREWARM): result[cell]=candidates[cell]
	return result
