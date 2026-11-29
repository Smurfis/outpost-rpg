extends "res://scripts/world/terrain_city_lab.gd"
## Isolated visual prototype on the Goblin branch's existing city plan.
## Uses the shared marker contract from continuous-world-integration.
## Not a physical NPC controller; no live RPG saves or terrain streaming edits.
const POPULATION_MARKERS = preload("res://scripts/world/goblin_city_marker_fixture.gd")
const GOBLIN_VISUAL = preload("res://scripts/world/goblin_city_visual.gd")
const VISUAL_LIMIT := 12
var population: Node3D

func _build() -> void:
	super._build()
	population = null
	if not city_ready or regional_architecture != "goblin": return
	population = Node3D.new()
	population.name = "GoblinPopulationPreview"
	city.add_child(population)
	var markers := POPULATION_MARKERS.new().build(plan)
	var count := 0
	for marker: Dictionary in markers:
		if count >= VISUAL_LIMIT: break
		if GOBLIN_VISUAL.model_for_role(str(marker.role)).is_empty(): continue
		var p: Vector3i = marker.position
		var actor := Node3D.new()
		actor.position = Vector3(p) + Vector3(0.5, 0.0, 0.5)
		population.add_child(actor)
		if GOBLIN_VISUAL.attach(actor, marker) == null:
			actor.queue_free()
			continue
		count += 1
	status.text += " | %d animated Goblins (visual preview)" % count
	print("GOBLIN CITY VISUAL PREVIEW count=", count)
