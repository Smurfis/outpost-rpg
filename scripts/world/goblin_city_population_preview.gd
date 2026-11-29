extends "res://scripts/world/terrain_city_lab.gd"
## Isolated visual prototype on the Goblin branch's existing city plan.
## Uses a snapshot of the shared marker contract from continuous-world-integration.
## Not a physical NPC controller; no live RPG saves or terrain streaming edits.
const POPULATION_MARKERS = preload("res://scripts/world/goblin_city_marker_fixture.gd")
const GOBLIN_VISUAL = preload("res://scripts/world/goblin_city_visual.gd")
const VISUAL_LIMIT := 12
const PATROL_SPEED := 0.9
var population: Node3D
var patrols: Array[Dictionary] = []

func _build() -> void:
	patrols.clear()
	super._build()
	population = null
	if not city_ready or regional_architecture != "goblin": return
	population = Node3D.new()
	population.name = "GoblinPopulationPreview"
	city.add_child(population)
	var markers := POPULATION_MARKERS.new().build(plan)
	# Prefer a varied small group before filling the remaining budget.
	var ordered: Array[Dictionary] = []
	var seen_models := {}
	for marker: Dictionary in markers:
		var model_id := GOBLIN_VISUAL.model_for_role(str(marker.role))
		if model_id.is_empty() or seen_models.has(model_id): continue
		seen_models[model_id] = true
		ordered.append(marker)
	for marker: Dictionary in markers:
		if not ordered.has(marker): ordered.append(marker)
	var count := 0
	for marker: Dictionary in ordered:
		if count >= VISUAL_LIMIT: break
		if GOBLIN_VISUAL.model_for_role(str(marker.role)).is_empty(): continue
		var p: Vector3i = marker.position
		var actor := Node3D.new()
		actor.position = Vector3(p) + Vector3(0.5, 0.0, 0.5)
		population.add_child(actor)
		if GOBLIN_VISUAL.attach(actor, marker) == null:
			actor.queue_free()
			continue
		var route := grid.get_id_path(Vector2i(p.x,p.z), marker.door)
		var valid := route.size() > 1
		for i in range(1,route.size()):
			if absi(plan.height_at(route[i])-plan.height_at(route[i-1])) > 1:
				valid = false
				break
		if valid:
			patrols.append({"actor":actor,"route":route,"index":1,"direction":1})
		count += 1
	status.text += " | %d animated Goblins (visual preview)" % count
	print("GOBLIN CITY VISUAL PREVIEW count=", count, " patrols=", patrols.size())

func _process(delta: float) -> void:
	super._process(delta)
	if not city_ready: return
	for patrol in patrols:
		var actor: Node3D = patrol.actor
		if not is_instance_valid(actor): continue
		var route: Array = patrol.route
		var index: int = patrol.index
		var cell: Vector2i = route[index]
		# Stop when a lab edit invalidates either current or destination floor.
		var current := Vector2i(floori(actor.position.x), floori(actor.position.z))
		if not plan.walkable(current) or not plan.walkable(cell): continue
		if absi(plan.height_at(current)-plan.height_at(cell)) > 1: continue
		var target := _standing(cell)
		actor.position = actor.position.move_toward(target, PATROL_SPEED*minf(delta,0.1))
		if actor.position.distance_to(target) < 0.01:
			actor.position = target
			var direction: int = patrol.direction
			if index == route.size()-1: direction = -1
			elif index == 0: direction = 1
			patrol.direction = direction
			patrol.index = index + direction
