extends SceneTree
const SERVICE = preload("res://scripts/ui/notification_service.gd")
const PIXEL = preload("res://scripts/vfx/pixel_feedback.gd")

class TestControls extends Node:
	var modal := false
	func modal_open() -> bool:
		return modal

class TestGame extends Node3D:
	var controls: Node
	var hero: Node3D

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var service := SERVICE.new()
	var game := TestGame.new()
	root.add_child(game)
	service.setup(game)
	game.add_child(service)
	service.feedback("Cannot build here")
	service.feedback("Cannot build here")
	assert(service.active.size() == 1)
	assert(SERVICE.legacy_color("Cannot build here") == SERVICE.ERROR_COLOR)
	assert(not SERVICE.is_announcement("Cannot build here"))
	assert(SERVICE.is_announcement("LEVEL UP! Level 2"))
	service.loot("copper_ore", 1)
	service.loot("copper_ore", 2)
	assert(service.active.size() == 2)
	assert(service.active[1]["amount"] == 3)
	assert(service.active[1]["label"].text == "+3 Copper Ore")
	service.experience(2)
	service.experience(3)
	assert(service.active[2]["label"].text == "+5 XP")
	service.warning("Not enough stamina")
	service.healing(10)
	assert(service.active.size() == SERVICE.MAX_ACTIVE)
	assert(service.pool.size() == SERVICE.MAX_ACTIVE)
	assert(service.active[0]["key"] == "message:Cannot build here")
	assert(service.active[1]["key"] == "message:Not enough stamina")
	service.loot("wood", 5)
	assert(service.active[0]["key"] == "message:Cannot build here")
	assert(service.active[2]["key"] == "heal")
	service._process(0.6)
	var motion_before: float = service.active[0]["motion_age"]
	service.error("Cannot build here")
	assert(service.active[0]["motion_age"] == motion_before)
	assert(float(service.active[0]["age"]) <= 0.15)
	assert(service.active[0]["priority"] == SERVICE.PRIORITY_ERROR)
	for label in service.pool:
		assert(label.mouse_filter == Control.MOUSE_FILTER_IGNORE)
	var impact := Vector3(2, 3, 4)
	var burst := PIXEL.emit_feedback(game, impact, 6.0, Color.RED)
	assert(burst.get_node_or_null("PixelFragments") != null)
	assert(burst.get_node_or_null("DamageNumber") == null)
	assert(service.combat_active.size() == 1)
	var first: Label3D = service.combat_active[0]["label"]
	assert(first.text == "-6" and not first.no_depth_test)
	assert(first.global_position.is_equal_approx(impact + Vector3.UP * 0.8))
	for i in range(20):
		assert(service.damage_at(game, impact, i + 1, Color.RED))
	assert(service.combat_active.size() == SERVICE.MAX_COMBAT)
	assert(service.combat_pool.size() == SERVICE.MAX_COMBAT)
	assert(service.active.size() == SERVICE.MAX_ACTIVE)
	var outside := Node3D.new()
	root.add_child(outside)
	var fallback := PIXEL.emit_feedback(outside, impact, 4.0)
	assert(fallback.get_node_or_null("DamageNumber") != null)
	service._process(3.0)
	assert(service.combat_active.is_empty())
	for number in service.combat_pool:
		assert(not number.visible)
	outside.queue_free()
	assert(service.active.is_empty())
	assert(not service.is_processing())
	for label in service.pool:
		assert(not label.visible)
	await _check_projection()
	print("Floating notification pool, deduplication, aggregation and expiry: PASS")
	quit()

func _check_projection() -> void:
	var viewport := SubViewport.new()
	viewport.size = Vector2i(640, 360)
	viewport.own_world_3d = true
	root.add_child(viewport)
	var game := TestGame.new()
	viewport.add_child(game)
	var camera := Camera3D.new()
	game.add_child(camera)
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = 12.0
	camera.position = Vector3(0, 5, 10)
	camera.look_at(Vector3(0, 2, 0))
	camera.make_current()
	var hero := Node3D.new()
	game.add_child(hero)
	game.hero = hero
	var controls := TestControls.new()
	game.add_child(controls)
	game.controls = controls
	var service := SERVICE.new()
	service.setup(game)
	game.add_child(service)
	await process_frame
	service.error("Cannot build here")
	service._process(0.2)
	var warning: Label = service.active[0]["label"]
	var start_x := warning.position.x
	hero.position.x = 2.0
	service._render()
	assert(warning.position.x > start_x + 20.0)
	var hero_x := warning.position.x
	controls.modal = true
	service._render()
	assert(absf(warning.position.x + warning.size.x * 0.5 - 320.0) < 2.0)
	assert(absf(warning.position.x - hero_x) > 20.0)
	controls.modal = false
	camera.position.x += 2.0
	service._render()
	assert(absf(warning.position.x - start_x) < 2.0)
	# At the upper edge the error must remain visible; lower priority
	# messages may be suppressed rather than overlap.
	hero.position.y = 20.0
	service.warning("Not enough stamina")
	service.loot("wood", 3)
	service._render()
	assert(warning.visible and warning.position.y >= 8.0)
	for entry in service.active:
		var label: Label = entry["label"]
		if label != warning and label.visible:
			assert(not warning.get_rect().intersects(label.get_rect()))
	viewport.size = Vector2i(320, 180)
	service._render()
	assert(warning.visible and warning.position.x >= 0.0)
	assert(warning.get_rect().end.x <= 320.0)
	viewport.queue_free()
	await process_frame
