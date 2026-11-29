extends RefCounted
## Snapshot of the integration branch marker planner for the isolated preview.
## Integration must use city_population_markers.gd from its owning branch instead.
## Semantic, deterministic addresses only. No actor is spawned by the planner.
## Positions remain city-local; permanent identity uses exact region integers.
const DIRS: Array[Vector2i] = [Vector2i.RIGHT,Vector2i.LEFT,Vector2i.DOWN,Vector2i.UP]

func build(plan) -> Array[Dictionary]:
	var reachable := _reachable(plan)
	var lots: Array = plan.entrances.keys()
	lots.sort_custom(func(a: Vector2i,b: Vector2i) -> bool: return a.y < b.y or (a.y == b.y and a.x < b.x))
	var result: Array[Dictionary] = []
	for lot: Vector2i in lots:
		var door: Vector2i = plan.entrances[lot]
		var interior := _interior_position(plan,lot,door,reachable)
		if interior == Vector2i(-1,-1): continue
		var kind: String = plan.districts[lot]
		var identity := "%d:%d:%d:%d:%d" % [plan.region.seed_value,plan.region.region_x,plan.region.region_z,lot.x,lot.y]
		# Match the existing interior furnishing's deterministic role selection.
		var digest := (identity+":purpose").sha256_buffer()
		var role := "resident"
		match kind:
			"house": role = ["resident","workshop","storage"][int(digest[0])%3]
			"tower": role = "guard_post"
			"market": role = "market"
			"garden": role = "garden"
			"ruin": role = "ruin"
		result.append({"id": "city:%s" % identity.sha256_text(), "lot":lot,"kind":kind,"role":role,"door":door,"position":Vector3i(interior.x,plan.height_at(interior)+1,interior.y)})
	return result

func _reachable(plan) -> Dictionary:
	if not plan.walkable(plan.start): return {}
	var visited := {plan.start:true}
	var queue: Array[Vector2i] = [plan.start]
	var index := 0
	while index < queue.size():
		var p := queue[index]
		index += 1
		for d in DIRS:
			var q := p+d
			if not visited.has(q) and plan.walkable(q) and absi(plan.height_at(q)-plan.height_at(p)) <= 1:
				visited[q] = true
				queue.append(q)
	return visited

func _interior_position(plan,lot: Vector2i,door: Vector2i,reachable: Dictionary) -> Vector2i:
	var base := lot*8
	var best := Vector2i(-1,-1)
	var best_score := 99999
	for z in range(2,6):
		for x in range(2,6):
			var p := base+Vector2i(x,z)
			if not reachable.has(p): continue
			var score := absi(p.x-door.x)+absi(p.y-door.y)
			if score < best_score:
				best = p
				best_score = score
	return best
