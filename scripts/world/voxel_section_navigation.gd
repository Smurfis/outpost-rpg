extends RefCounted
## Shared bounded voxel-floor navigation. Unknown/unloaded voxels are blocked.
const STORE = preload("res://scripts/world/voxel_section_store.gd")
const DIRS: Array[Vector2i] = [Vector2i.RIGHT,Vector2i.LEFT,Vector2i.DOWN,Vector2i.UP]
const MAX_SEARCH := 4096

func loaded(store: STORE, p: Vector3i) -> bool:
	return store.generated.has(STORE.section_key_at(p.x,p.y,p.z))

## p is the empty foot voxel above a solid floor. Two empty voxels of headroom.
func walkable(store: STORE, p: Vector3i) -> bool:
	var below := p+Vector3i.DOWN
	var head := p+Vector3i.UP
	return loaded(store,below) and loaded(store,p) and loaded(store,head) and store.voxel_at(below) != STORE.AIR and store.voxel_at(p) == STORE.AIR and store.voxel_at(head) == STORE.AIR

func route(store: STORE, start: Vector3i, goal: Vector3i, accept: Callable = Callable(), search_limit: int=MAX_SEARCH) -> Array[Vector3i]:
	var empty: Array[Vector3i] = []
	if not walkable(store,start) or not walkable(store,goal): return empty
	if accept.is_valid() and (not accept.call(start) or not accept.call(goal)): return empty
	var visited: Dictionary = {start:start}
	var queue: Array[Vector3i] = [start]
	var index := 0
	while index < queue.size() and index < clampi(search_limit,1,MAX_SEARCH):
		var p := queue[index]
		index += 1
		if p == goal:
			var path: Array[Vector3i] = [p]
			while p != start:
				p = visited[p]
				path.append(p)
			path.reverse()
			return path
		for d in DIRS:
			for dy in [0,1,-1]:
				var q := p+Vector3i(d.x,dy,d.y)
				if visited.has(q) or not walkable(store,q): continue
				if accept.is_valid() and not accept.call(q): continue
				# Stepping up requires headroom at the departure column too.
				if dy == 1 and (not loaded(store,p+Vector3i(0,2,0)) or store.voxel_at(p+Vector3i(0,2,0)) != STORE.AIR): continue
				visited[q] = p
				queue.append(q)
				break
	return empty
