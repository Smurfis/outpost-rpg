extends RefCounted
## Conservative section graph experiment, not a proof of camera occlusion.
## Seed every external boundary and explicitly supplied camera/near-plane cell.
## The neighbour surface is potentially visible even if it has no air exit.
const V=preload("res://scripts/world/voxel_section_visibility.gd")
const DIRECTIONS: Array[Vector3i]=[Vector3i.RIGHT,Vector3i.LEFT,Vector3i.UP,Vector3i.DOWN,Vector3i.BACK,Vector3i.FORWARD]
const MAX_SECTIONS:=128

static func rows_for(record: Dictionary) -> PackedInt32Array:
	if not record.get("complete",false): return V.open_rows()
	var rows: Variant=record.get("rows")
	if not rows is PackedInt32Array or rows.size()!=6: return V.open_rows()
	for i in 6:
		if rows[i]<0 or rows[i]>63: return V.open_rows()
		for j in 6:
			if bool(rows[i]&(1<<j))!=bool(rows[j]&(1<<i)): return V.open_rows()
	return rows

static func traverse(records: Dictionary, camera_seeds: Array[Vector3i],budget: int=768) -> Dictionary:
	var visible: Dictionary={}
	if records.size()>MAX_SECTIONS or budget<0:
		for p in records: visible[p]=true
		return {"complete":false,"visible":visible,"visited":0}
	var queue: Array[Vector4i]=[]
	var seen: Dictionary={}
	# An absent adjacent section could contain air. Its neighbour is a
	# potential first hit, and its corresponding incoming face is a seed.
	for p: Vector3i in records:
		for face in 6:
			if not records.has(p+DIRECTIONS[face]): _enqueue(p,face,queue,seen)
	for p in camera_seeds:
		if not records.has(p): continue
		visible[p]=true
		# Camera inside section could be in any air component. No incoming
		# face restriction is valid here, so seed all adjacent sections.
		for face in 6:
			var q:=p+DIRECTIONS[face]
			if records.has(q): _enqueue(q,face^1,queue,seen)
	var cursor:=0
	while cursor<queue.size():
		if cursor>=budget:
			for p in records: visible[p]=true
			return {"complete":false,"visible":visible,"visited":cursor}
		var item:=queue[cursor]
		cursor+=1
		var p:=Vector3i(item.x,item.y,item.z)
		visible[p]=true
		var rows:=rows_for(records[p])
		var exits:=rows[item.w]
		for face in 6:
			if (exits&(1<<face))==0: continue
			var q:=p+DIRECTIONS[face]
			if records.has(q): _enqueue(q,face^1,queue,seen)
	return {"complete":true,"visible":visible,"visited":cursor}

static func _enqueue(p: Vector3i,face: int,queue: Array[Vector4i],seen: Dictionary) -> void:
	var state:=Vector4i(p.x,p.y,p.z,face)
	if seen.has(state): return
	seen[state]=true
	queue.append(state)

## The near-plane AABB is deliberately larger than the actual rectangle.
## Orthographic rays may begin in sections other than the camera's own.
static func seed_near_bounds(section_bounds: Dictionary,near_bounds: AABB) -> Array[Vector3i]:
	var result: Array[Vector3i]=[]
	if not near_bounds.position.is_finite() or not near_bounds.size.is_finite():
		for section: Vector3i in section_bounds: result.append(section)
		return result
	var padded:=near_bounds.grow(0.01)
	for section: Vector3i in section_bounds:
		var bounds: AABB=section_bounds[section]
		if not bounds.position.is_finite() or not bounds.size.is_finite() or padded.intersects(bounds): result.append(section)
	return result
