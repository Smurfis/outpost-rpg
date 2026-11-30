extends SceneTree
const SERVICE = preload("res://scripts/ui/notification_service.gd")
const PIXEL = preload("res://scripts/vfx/pixel_feedback.gd")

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
	service._process(2.0)
	assert(service.combat_active.is_empty())
	for number in service.combat_pool:
		assert(not number.visible)
	outside.queue_free()
	assert(service.active.is_empty())
	assert(not service.is_processing())
	for label in service.pool:
		assert(not label.visible)
	print("Floating notification pool, deduplication, aggregation and expiry: PASS")
	quit()
