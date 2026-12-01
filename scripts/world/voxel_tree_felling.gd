extends RefCounted
## Only the forest descriptor's natural trunk and canopy are eligible.
## Unknown/unloaded cells never authorize partial removal.
const CATALOG = preload("res://scripts/world/voxel_block_catalog.gd")
const PROFILE = preload("res://scripts/world/voxel_forest_profile.gd")
const NEIGHBORS := [Vector3i.LEFT, Vector3i.RIGHT, Vector3i.UP, Vector3i.DOWN, Vector3i.FORWARD, Vector3i.BACK]
const MAX_CELLS := 160

static func plan(query, profile, cut: Vector3i, obstructed: Callable) -> Dictionary:
	var region := Vector2i(floori(float(cut.x) / PROFILE.TREE_SPACING), floori(float(cut.z) / PROFILE.TREE_SPACING))
	var desc: Dictionary = profile.tree_descriptor(region)
	if desc.is_empty() or profile.tree_voxel(desc, cut) != CATALOG.LOG:
		return {"status": "ordinary"}
	var root: Vector3i = desc.root
	var lo: Vector3i = desc.minimum
	var hi: Vector3i = desc.maximum
	var live := {}
	for z in range(lo.z, hi.z):
		for y in range(lo.y, hi.y):
			for x in range(lo.x, hi.x):
				var p := Vector3i(x,y,z)
				var expected: int = profile.tree_voxel(desc,p)
				if expected == CATALOG.AIR:
					continue
				var sample: Dictionary = query.sample_cell(p)
				if sample.status != "loaded":
					return {"status": "defer"}
				if sample.id == expected:
					live[p] = expected
	if live.get(cut,0) != CATALOG.LOG:
		return {"status":"ordinary"}
	var start := cut + Vector3i.UP
	if live.get(start,0) != CATALOG.LOG:
		return {"status":"ordinary"}
	# Flood the connected portion above the cut; reject if it connects back
	# to lower trunk/ground or rests on an external full cube.
	var queue: Array[Vector3i] = [start]
	var visited := {start: true}
	var index := 0
	while index < queue.size():
		var p := queue[index]
		index += 1
		if p.y <= cut.y:
			return {"status":"ordinary"}
		if obstructed.call(p):
			return {"status":"defer"}
		for direction in NEIGHBORS:
			var n: Vector3i = p + direction
			if n == cut:
				continue
			if live.has(n):
				if not visited.has(n):
					visited[n] = true
					queue.append(n)
			elif live[p] == CATALOG.LOG and direction != Vector3i.UP:
				var sample: Dictionary = query.sample_cell(n)
				if sample.status != "loaded":
					return {"status":"defer"}
				if sample.full_support:
					return {"status":"ordinary"}
		if queue.size() >= MAX_CELLS:
			return {"status":"defer"}
	if obstructed.call(cut):
		return {"status":"defer"}
	var cells: Array[Dictionary] = [{"cell":cut,"id":CATALOG.LOG}]
	for p in queue:
		cells.append({"cell":p,"id":int(live[p])})
	return {"status":"fell","cells":cells,"root":root,"cut":cut}
