extends SceneTree
const RESOURCE = preload("res://scripts/resource_node.gd")
const PATH = preload("res://scripts/navigation/crafting_station_path.gd")
var failures := 0

func _initialize() -> void:
	call_deferred("run")

func check(ok: bool, message: String) -> void:
	if ok:
		print("PASS WORLD NAV: " + message)
	else:
		failures += 1
		push_error("FAIL WORLD NAV: " + message)

func run() -> void:
	root.set_meta("outpost_new_adventure", true)
	var game = load("res://scenes/main.tscn").instantiate()
	game.save_path = "user://resource-navigation-test.json"
	root.add_child(game)
	await physics_frame
	for enemy in get_nodes_in_group("enemies"):
		enemy.set_physics_process(false)
	for kind in ["wood", "stone", "iron", "coal", "clay", "reeds", "shrimp"]:
		var resource = RESOURCE.new()
		game.add_child(resource)
		resource.global_position = Vector3(0, 0, -5)
		resource.setup(kind)
		check((resource.solid_body != null) == (kind in ["wood", "stone", "iron", "coal", "clay"]), kind + " uses the expected player collision")
		resource.queue_free()
	await physics_frame
	var obstacle = RESOURCE.new()
	game.add_child(obstacle)
	obstacle.global_position = Vector3(0, 0, -5)
	obstacle.setup("wood")
	await physics_frame
	var space: PhysicsDirectSpaceState3D = game.get_world_3d().direct_space_state
	var ray := PhysicsRayQueryParameters3D.create(Vector3(-2, 1, -5), Vector3(2, 1, -5), 1, [game.hero.get_rid()])
	var hit: Dictionary = space.intersect_ray(ray)
	check(hit.get("collider") == obstacle.solid_body, "Tree blocks a physical player-height ray")
	var start := Vector3(-4, 0.35, -5)
	var finish := Vector3(4, 0.0, -5)
	game.hero.global_position = start
	await physics_frame
	var path: PackedVector3Array = PATH.plan_world(game, game.hero.global_position, finish)
	var detours: bool = false
	for point in path:
		if absf(point.z + 5.0) >= 1.0:
			detours = true
	check(not path.is_empty() and detours, "Click route goes around a solid tree")
	game.hero.move_along_station_path(path)
	for i in range(300):
		await physics_frame
		if not game.hero.interaction_moving:
			break
	check(Vector2(game.hero.global_position.x - finish.x, game.hero.global_position.z - finish.z).length() < 1.0, "Player follows the detour without getting stuck")
	for i in range(obstacle.max_hits):
		obstacle.harvest()
	await physics_frame
	check(obstacle.solid_body.collision_layer == 0, "Depleted tree no longer blocks movement")
	obstacle._process(obstacle.recovery + 1.0)
	await physics_frame
	check(obstacle.solid_body.collision_layer == 1, "Regrown tree becomes solid again")
	obstacle.queue_free()
	await physics_frame
	var manager = game.get_node("Dungeons")
	var portal = manager.entrances.values()[0]
	game.hero.global_position = portal.global_position + Vector3(0, 0.35, 6)
	await physics_frame
	check(game.controls.approach(portal), "Reachable dungeon entrance accepts a route")
	for i in range(400):
		await physics_frame
		if manager.dimmer.visible:
			break
	check(manager.dimmer.visible and manager.chosen_portal == portal, "Following dungeon route opens the selected entrance")
	manager._cancel_dialog()
	game.inventory.coins = 11
	game.inventory.silver = 4
	game.inventory.gold = 2
	game.inventory.copper = 3
	game.hud._refresh_wallet(game.inventory)
	check(not game.hud.wallet_coin.visible and not game.hud.wallet_currency_icons.coins.visible and not game.hud.wallet_currency_icons.gems.visible, "HUD hides separate coins and gems")
	check(game.hud.wallet_currency_rows.copper.text == "14" and game.hud.wallet_currency_rows.silver.text == "4", "Legacy coins remain visible as copper without changing silver")
	game.queue_free()
	await process_frame
	print("WORLD NAV RESULT: %d failures" % failures)
	quit(1 if failures else 0)
