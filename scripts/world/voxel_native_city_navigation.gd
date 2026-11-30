extends RefCounted
## Bounded route queries against the CURRENT resident editable blocks.
## Never trust original blueprint floors after the player edits them.
const CATALOG = preload("res://scripts/world/voxel_block_catalog.gd")
const MAX_VISITS := 144
const DIRECTIONS := [Vector3i.LEFT,Vector3i.RIGHT,Vector3i.FORWARD,Vector3i.BACK]
var query

func _init(terrain_query = null) -> void:
	query = terrain_query

var last_visits:=0
var last_samples:=0
var last_cache_hits:=0

func walkable(feet: Vector3i) -> bool:
	return _walkable(feet,{},{})

# The cache exists for one synchronous route only. A later search must
# read live terrain again, including edits and newly unloaded cells.
func _sample(cell: Vector3i,cache: Dictionary) -> Dictionary:
	if cache.has(cell):
		last_cache_hits+=1
		return cache[cell]
	var value: Dictionary=query.sample_cell(cell)
	cache[cell]=value
	last_samples+=1
	return value

func _walkable(feet: Vector3i,cells: Dictionary,walkability: Dictionary) -> bool:
	if walkability.has(feet):
		last_cache_hits+=1
		return bool(walkability[feet])
	var floor_sample:=_sample(feet+Vector3i.DOWN,cells)
	var valid: bool=floor_sample.get("status")=="loaded" and floor_sample.get("full_support",false)
	if valid:
		for y in range(2):
			var sample:=_sample(feet+Vector3i.UP*y,cells)
			if sample.get("status")!="loaded" or sample.get("solid",true):
				valid=false
				break
	walkability[feet]=valid
	return valid

func route(start: Vector3i,goal: Vector3i) -> Array[Vector3i]:
	var empty: Array[Vector3i] = []
	last_visits=0
	last_samples=0
	last_cache_hits=0
	var cells: Dictionary={}
	var walkability: Dictionary={}
	if not _walkable(start,cells,walkability) or not _walkable(goal,cells,walkability):
		return empty
	if start==goal:
		return empty
	var frontier: Array[Vector3i] = [start]
	var parent := {start:start}
	var costs := {start:0}
	var visits := 0
	while not frontier.is_empty() and visits<MAX_VISITS:
		# Small bounded A*, Manhattan XZ heuristic remains admissible.
		var best := 0
		var score := 999999
		for i in range(frontier.size()):
			var p := frontier[i]
			var estimate: int = int(costs[p])+absi(p.x-goal.x)+absi(p.z-goal.z)
			if estimate<score:
				score=estimate
				best=i
		var current: Vector3i = frontier[best]
		frontier.remove_at(best)
		visits += 1
		last_visits=visits
		if current==goal:
			var path: Array[Vector3i] = []
			var p := goal
			while p!=start:
				path.push_front(p)
				p=parent[p]
			return path
		for direction in DIRECTIONS:
			for rise in [0,1,-1]:
				var next: Vector3i = current+direction+Vector3i.UP*rise
				if absi(next.x-start.x)>16 or absi(next.z-start.z)>16 or absi(next.y-start.y)>8:
					continue
				var cost: int = int(costs[current])+1
				if cost>=int(costs.get(next,999999)) or not _walkable(next,cells,walkability):
					continue
				# An upward step needs a clear head above the current cell.
				if rise>0:
					var head: Dictionary = _sample(current+Vector3i.UP*2,cells)
					if head.get("status")!="loaded" or head.get("solid",true):
						continue
				costs[next]=cost
				parent[next]=current
				if not frontier.has(next):
					frontier.append(next)
	return empty
