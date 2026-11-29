extends SceneTree
const VISUAL = preload("res://scripts/world/goblin_city_visual.gd")
const MARKERS = preload("res://scripts/world/goblin_city_marker_fixture.gd")
const PLAN = preload("res://scripts/world/terrain_city_lab_plan.gd")
var failures := 0

func _initialize() -> void:
	call_deferred("_run")

func check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		push_error(message)

func _run() -> void:
	var plan := PLAN.new()
	check(plan.generate(64012, 0, 0, "goblin"), "City plan generation")
	var markers := MARKERS.new().build(plan)
	check(not markers.is_empty(), "Reachable semantic markers exist")
	check(markers == MARKERS.new().build(plan), "Marker identities and order deterministic")
	var ids := {}
	for marker in markers:
		check(not ids.has(marker.id), "Marker identity unique")
		ids[marker.id] = true
		var p: Vector3i = marker.position
		check(plan.walkable(Vector2i(p.x, p.z)), "Marker floor walkable")
	check(VISUAL.model_for_role("guard_post") == "goblin-archer", "Tower gets archer")
	check(VISUAL.model_for_role("workshop") == "goblin-bomber", "Workshop gets bomber")
	check(VISUAL.model_for_role("temple") == "goblin-shaman", "Temple gets shaman")
	check(VISUAL.model_for_role("plaza") == "goblin-drummer", "Plaza gets drummer")
	check(VISUAL.model_for_role("palace").is_empty(), "King deferred")
	var actor := CharacterBody3D.new()
	actor.collision_layer = 2
	actor.collision_mask = 1
	actor.position = Vector3(3, 2, 7)
	root.add_child(actor)
	var collider := CollisionShape3D.new()
	collider.shape = CapsuleShape3D.new()
	actor.add_child(collider)
	var placeholder := MeshInstance3D.new()
	placeholder.mesh = BoxMesh.new()
	actor.add_child(placeholder)
	var hidden := MeshInstance3D.new()
	hidden.visible = false
	actor.add_child(hidden)
	var marker := {"id":"city:test", "role":"guard_post"}
	check(VISUAL.attach(actor, marker, [placeholder], func(_path): return null) == null, "Missing model fails closed")
	check(placeholder.visible, "Missing model preserves placeholder")
	var adapter := VISUAL.attach(actor, marker, [placeholder, hidden])
	check(adapter != null, "Real optimized model attached")
	if adapter != null:
		check(not placeholder.visible and not hidden.visible, "Only supplied cosmetic meshes hidden")
		check(VISUAL.attach(actor, marker, [placeholder]) == adapter, "Repeated attachment idempotent")
		check(VISUAL.attach(actor, {"id":"city:other","role":"resident"}) == null, "Reject identity mismatch")
		check(actor.position == Vector3(3,2,7) and collider.get_parent() == actor and actor.collision_layer == 2, "Preserves movement and collision owner")
		var animation: AnimationPlayer = adapter.get("animation")
		check(animation.has_animation("idle") and animation.has_animation("walk"), "Animation clips available")
		await process_frame
		actor.position.x += 1.0
		await process_frame
		await process_frame
		actor.remove_child(adapter)
		adapter.free()
		check(placeholder.visible and not hidden.visible, "Original visibility restored on detach")
	actor.free()
	print("GOBLIN CITY VISUAL RESULT: %d failures" % failures)
	quit(0 if failures == 0 else 1)
