extends SceneTree
const SERVICE = preload("res://scripts/ui/notification_service.gd")

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var service := SERVICE.new()
	root.add_child(service)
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
	service._process(2.0)
	assert(service.active.is_empty())
	assert(not service.is_processing())
	for label in service.pool:
		assert(not label.visible)
	print("Floating notification pool, deduplication, aggregation and expiry: PASS")
	quit()
