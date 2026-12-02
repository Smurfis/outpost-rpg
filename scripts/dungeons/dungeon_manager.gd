extends Node3D
## Outpost dungeon integration layer. Register/unregister procedural chunks from v4.
## A separate save prevents conflicts with existing crafting/gear progression.
const RARITY = preload("res://scripts/dungeons/dungeon_rarity.gd")
const PORTAL = preload("res://scripts/dungeons/dungeon_portal.gd")
const INSTANCE = preload("res://scripts/dungeons/dungeon_instance.gd")
const THEME = preload("res://scripts/ui/material_theme.gd")
const PIXEL_SKIN = preload("res://scripts/ui/outpost_skin.gd")
const LAYOUT = preload("res://scripts/dungeons/dungeon_layout.gd")
const WORLD_SITES = preload("res://scripts/dungeons/world_site_registry.gd")
@export var save_path: String = "user://outpost_dungeon_clear_v1.json"
const INTERACTION_RADIUS: float = 3.25

@export var demo_chunk_fallback: bool = true
@export var tap_to_approach: bool = false # Keep original joystick as default; click-to-move is optional.

var game
var hero: CharacterBody3D
var chunks: Dictionary = {}
var entrances: Dictionary = {}
var completed_ids: Dictionary = {}
var floor_checkpoints: Dictionary = {}
var broken_props: Dictionary = {}
var world_sites = WORLD_SITES.new()
var world_site_nodes: Dictionary = {}
var world_site_save_valid: bool = true
var active_bonus_id: int = -1
var active_instance
var active_info: Dictionary = {}
var return_position: Vector3 = Vector3.ZERO
var run_number: int = 0
var approaching_portal: Area3D
var approaching_chest: bool = false
var chosen_portal: Area3D
var nearest_portal: Area3D

var interface_layer: CanvasLayer
var action_button: Button
var leave_button: Button
var progress_label: Label
var dimmer: ColorRect
var dialog_badge: Label
var dialog_title: Label
var dialog_stats: Label
var dialog_message: Label
var confirm_button: Button
var decline_button: Button

func _ready() -> void:
	_load_clears()
	_build_interface()
	call_deferred("_bind_game")

func _bind_game() -> void:
	game = get_parent()
	if game == null:
		return
	var ref: Variant = game.get("hero")
	if ref == null or not (ref is CharacterBody3D):
		# Parent must have completed its _ready() before the dungeon node binds.
		push_warning("DungeonManager waiting for Outpost player initialization")
		return
	hero = ref as CharacterBody3D
	# Classic restoration is a streamed RPG, not the fixed preview arena.
	if demo_chunk_fallback and not bool(get_tree().root.get_meta("outpost_classic_restoration", false)):
		_register_demo_chunks()

# v4 world streamer calls this for each loaded chunk. 'bounds' maps X/Z in
# world space. Pass terrain-approved placement positions to avoid blocked doors.
# When placements is nonempty, only those candidate slots are attempted.
func _restored_portal_allowed(site:Vector3)->bool:
	if not bool(get_tree().root.get_meta("outpost_classic_restoration",false)): return true
	# Portals belong to streamed wilderness, not the starter castle.
	# Reserve a margin for the oval monument's physical footprint.
	var castle=preload("res://scripts/world/classic_starter_castle.gd")
	for dx:float in [-3.0,0.0,3.0]:
		for dz:float in [-3.0,0.0,3.0]:
			if castle.protected_ground(site.x+dx,site.z+dz): return false
	return site.is_finite()

func register_chunk(chunk_key: String, bounds: Rect2, chunk_quality: int, placements: Array = [], force_quality: bool = false) -> void:
	if bool(get_tree().root.get_meta("outpost_classic_restoration",false)) and (placements.is_empty() or chunk_key.begins_with("preview_")): return
	if chunk_key.is_empty() or chunks.has(chunk_key):
		return
	var quality: int = RARITY.bounded(chunk_quality)
	var random := RandomNumberGenerator.new()
	random.seed = int(absi(hash(chunk_key)) + 51879)
	var maximum: int = RARITY.max_entrances(quality)
	if not placements.is_empty():
		maximum = mini(maximum, placements.size())
	var owned: Array[String] = []
	for index in range(maximum):
		var entrance_id: String = "%s:%d" % [chunk_key, index]
		if completed_ids.has(entrance_id):
			continue
		var site: Vector3
		if not placements.is_empty():
			if not (placements[index] is Vector3):
				continue
			site = placements[index]
		else:
			var margin_x: float = maxf(2.8, bounds.size.x * 0.17)
			var margin_z: float = maxf(2.8, bounds.size.y * 0.17)
			var x: float = random.randf_range(bounds.position.x + margin_x, bounds.end.x - margin_x)
			var z: float = random.randf_range(bounds.position.y + margin_z, bounds.end.y - margin_z)
			site = Vector3(x, 0.0, z)
		if not _restored_portal_allowed(site): continue
		var entrance_quality: int = quality if force_quality else RARITY.roll_quality(quality, random)
		var portal = PORTAL.new()
		add_child(portal)
		portal.global_position = (get_parent() as Node3D).to_global(site)
		portal.configure(entrance_id, chunk_key, entrance_quality)
		portal.selected.connect(_on_portal_selected)
		entrances[entrance_id] = portal
		owned.append(entrance_id)
	chunks[chunk_key] = {"quality": quality, "portals": owned}

func unregister_chunk(chunk_key: String) -> void:
	if not chunks.has(chunk_key):
		return
	var state: Dictionary = chunks[chunk_key]
	for id in state.get("portals", []):
		_remove_entrance(str(id))
	chunks.erase(chunk_key)

## Streaming owns only the visual entrance. The registry survives unloading.
func register_world_site(site_id: String, world_seed: int, entrance: Vector3i, chunk_key: String) -> void:
	if not _restored_portal_allowed(Vector3(entrance)+Vector3(0.5,0,0.5)): return
	if not world_sites.sites.has(site_id):
		if not world_sites.register_site(site_id, world_seed, entrance, [chunk_key]):
			return
		_save_clears()
	var site: Dictionary = world_sites.sites[site_id]
	if chunk_key not in site.chunks or world_site_nodes.has(site_id):
		return
	var stored: Array = site.entrance
	if not _restored_portal_allowed(Vector3(float(stored[0])+0.5,float(stored[1]),float(stored[2])+0.5)): return
	var portal = PORTAL.new()
	add_child(portal)
	portal.scale = Vector3.ONE * 0.45
	portal.global_position = (get_parent() as Node3D).to_global(Vector3(float(stored[0]) + 0.5, float(stored[1]), float(stored[2]) + 0.5))
	portal.configure(site_id, chunk_key, RARITY.COMMON)
	portal.dungeon_title = "Goblin Mineshaft"
	portal.set_meta("display_name", portal.dungeon_title)
	portal.label.text = "GOBLIN MINESHAFT"
	portal.selected.connect(_on_portal_selected)
	entrances[site_id] = portal
	world_site_nodes[site_id] = portal

func unregister_world_site(site_id: String) -> void:
	if not world_site_nodes.has(site_id):
		return
	_remove_entrance(site_id)
	world_site_nodes.erase(site_id)

func _register_demo_chunks() -> void:
	# The current 46x46 starter map has no chunk streamer yet; show one
	# deterministic example per tier. The procedural v4 branch disables this.
	var examples: Array = [
		["preview_common", 0, Vector3(-18, 0, -18)],
		["preview_uncommon", 1, Vector3(18, 0, -18)],
		["preview_rare", 2, Vector3(-18, 0, 18)],
		["preview_epic", 3, Vector3(18, 0, 18)],
		["preview_legendary", 4, Vector3(0, 0, -19)]
	]
	for entry in examples:
		var site: Vector3 = entry[2]
		register_chunk(str(entry[0]), Rect2(Vector2(site.x - 7.0, site.z - 7.0), Vector2(14, 14)), int(entry[1]), [site], true)

func _physics_process(_delta: float) -> void:
	if hero == null or not is_instance_valid(hero):
		return
	# An interrupted portal dialog must never leave the character locked.
	# Only a visible confirmation dialog may own the interaction lock.
	if not dimmer.visible and hero.interaction_locked:
		hero.interaction_locked = false
	if dimmer.visible:
		return
	if active_instance != null:
		if not is_instance_valid(active_instance):
			active_instance = null
			return
		# Existing Outpost death handling returns the character to (0,0,0).
		# If that happens mid-dungeon, release the instance cleanly.
		if hero.global_position.distance_to(active_instance.global_position) > 350.0:
			_exit_current(false, true)
			return
		_update_dungeon_action()
	else:
		_update_overworld_action()

func _update_overworld_action() -> void:
	leave_button.visible = false
	progress_label.visible = false
	if approaching_portal != null:
		if not is_instance_valid(approaching_portal):
			approaching_portal = null
			hero.stop_interaction_move()
		else:
			var range_to_target: float = _flat_distance(hero.global_position, approaching_portal.global_position)
			if range_to_target <= INTERACTION_RADIUS:
				var arrived: Area3D = approaching_portal
				approaching_portal = null
				hero.stop_interaction_move()
				_prompt_to_enter(arrived)
				return
			if not hero.interaction_moving:
				approaching_portal = null
	nearest_portal = null
	var closest: float = INTERACTION_RADIUS
	for value in entrances.values():
		if not is_instance_valid(value):
			continue
		var portal: Area3D = value as Area3D
		var distance: float = _flat_distance(hero.global_position, portal.global_position)
		if distance < closest:
			closest = distance
			nearest_portal = portal
	action_button.visible = nearest_portal != null
	if nearest_portal != null:
		action_button.text = "✦ ENTER %s DUNGEON ✦" % RARITY.quality_name(int(nearest_portal.get("quality"))).to_upper()
		action_button.add_theme_stylebox_override("normal", THEME.style(THEME.SURFACE, RARITY.color(int(nearest_portal.get("quality")))))

func _update_dungeon_action() -> void:
	leave_button.visible = true
	progress_label.visible = true
	var remaining: int = int(active_instance.guards_remaining)
	var title: String = RARITY.quality_name(int(active_info.get("quality", 0))).to_upper()
	var current: int = int(active_instance.current_floor)
	var total: int = int(active_instance.floor_count)
	progress_label.text = "%s  •  FLOOR %d/%d  •  %s  •  %d GUARD(S)" % [title, current, total, str(active_instance.layout.get("pattern", "")).to_upper(), remaining]
	progress_label.add_theme_color_override("font_color", RARITY.color(int(active_info.get("quality", 0))))
	var distance: float = _flat_distance(hero.global_position, active_instance.chest_world_position())
	if approaching_chest:
		if distance <= INTERACTION_RADIUS:
			approaching_chest = false
			hero.stop_interaction_move()
			_claim_chest()
		elif not hero.interaction_moving:
			approaching_chest = false
	var nearby_bonus: int = -1 if world_sites.sites.has(str(active_info.get("id", ""))) else active_instance.nearest_bonus(hero.global_position, INTERACTION_RADIUS)
	action_button.visible = distance <= INTERACTION_RADIUS or nearby_bonus >= 0
	if nearby_bonus >= 0 and distance > INTERACTION_RADIUS:
		active_bonus_id = nearby_bonus
		action_button.text = "OPEN BONUS CACHE"
		action_button.disabled = false
	elif distance <= INTERACTION_RADIUS:
		active_bonus_id = -1
		if active_instance.current_floor < active_instance.floor_count:
			action_button.text = "STAIRS  •  NEXT FLOOR" if active_instance.can_advance_floor() else "STAIRS LOCKED"
			action_button.disabled = not active_instance.can_advance_floor()
		else:
			action_button.text = "OPEN FINAL CHEST" if active_instance.can_claim_chest() else "FINAL CHEST LOCKED"
			action_button.disabled = not active_instance.can_claim_chest()
	else:
		active_bonus_id = -1
		action_button.disabled = false


func _flat_distance(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()

func _on_portal_selected(portal: Area3D) -> void:
	if active_instance != null or dimmer.visible or hero == null:
		return
	if game.menu != null and game.menu.visible:
		return
	var dist: float = _flat_distance(hero.global_position, portal.global_position)
	if dist <= INTERACTION_RADIUS:
		_prompt_to_enter(portal)
	else:
		if tap_to_approach:
			approaching_portal = portal
			hero.move_to_interaction(portal.global_position)
			if game.hud != null:
				game.hud.toast("Approaching %s dungeon..." % RARITY.quality_name(int(portal.get("quality"))))
		else:
			approaching_portal = null
			hero.stop_interaction_move()
			if game.hud != null:
				game.hud.toast("Move closer to this dungeon entrance to inspect it.")

func _on_action_pressed() -> void:
	if active_instance != null:
		if active_bonus_id >= 0:
			_claim_bonus(active_bonus_id)
		else:
			_claim_chest()
	elif nearest_portal != null and is_instance_valid(nearest_portal):
		_prompt_to_enter(nearest_portal)

func _prompt_to_enter(portal: Area3D) -> void:
	if portal == null or not is_instance_valid(portal):
		return
	if active_instance != null or completed_ids.has(str(portal.get("entrance_id"))):
		return
	var site_id := str(portal.get("entrance_id"))
	if world_sites.sites.has(site_id):
		var site: Dictionary = world_sites.sites[site_id]
		if site.state == "undiscovered":
			world_sites.transition(site_id, "discovered")
			_save_clears()
		if site.state not in ["discovered", "active"]:
			if game.hud != null:
				game.hud.toast("The mineshaft has been cleared.")
			return
	approaching_portal = null
	hero.stop_interaction_move()
	chosen_portal = portal
	var tier: int = int(portal.get("quality"))
	var accent: Color = RARITY.color(tier)
	dialog_badge.text = "✦  %s PORTAL  ✦" % RARITY.quality_name(tier).to_upper()
	dialog_badge.add_theme_color_override("font_color", accent)
	dialog_title.text = str(portal.get("dungeon_title")).to_upper()
	dialog_title.add_theme_color_override("font_color", PIXEL_SKIN.CREAM)
	var profile: Dictionary = LAYOUT.profile(str(portal.get("entrance_id")), tier)
	var floors: int = int(profile.get("floors", 1))
	var info: Dictionary = LAYOUT.settings()
	var room_ranges: Array = info.get("room_ranges", [])
	var room_range: Array = room_ranges[tier]
	var multiplier: float = pow(float(profile.get("reward_multiplier", 1.3)), floors - 1)
	dialog_stats.text = "%d FLOORS     •     %d–%d ROOMS / FLOOR\nTREASURE BONUS   ×%.2f" % [floors, int(room_range[0]), int(room_range[1]), multiplier]
	dialog_message.text = "Defeat the guardians, climb the floors and claim the final treasure.\nLeaving early keeps this portal available."
	if world_sites.sites.has(site_id):
		dialog_message.text = "Explore the mineshaft and defeat its goblins.\nTreasure is unavailable while the site is being prepared."
	# Match the rarity of the selected entrance in the bronze button outline.
	for state in ["normal", "hover", "pressed"]:
		var style: StyleBoxFlat = confirm_button.get_theme_stylebox(state) as StyleBoxFlat
		if style != null:
			style.border_color = accent
	dimmer.visible = true
	action_button.visible = false
	hero.stop_interaction_move()
	hero.interaction_locked = true
	if game.hud != null:
		game.hud._reset_touch()

func _cancel_dialog() -> void:
	dimmer.visible = false
	chosen_portal = null
	approaching_portal = null
	if hero != null:
		hero.stop_interaction_move()
		hero.interaction_locked = false
	if game != null and game.hud != null:
		game.hud._reset_touch()

func _enter_confirmed() -> void:
	if chosen_portal == null or not is_instance_valid(chosen_portal):
		_cancel_dialog()
		return
	var portal: Area3D = chosen_portal
	_cancel_dialog()
	if hero == null:
		return
	approaching_portal = null
	approaching_chest = false
	return_position = hero.global_position
	active_info = {
		"id": str(portal.get("entrance_id")),
		"quality": int(portal.get("quality")),
		"origin": portal.global_position
	}
	var site_id := str(active_info["id"])
	if world_sites.sites.has(site_id) and world_sites.sites[site_id].state == "discovered":
		world_sites.transition(site_id, "active")
		_save_clears()
	run_number += 1
	var dungeon = INSTANCE.new()
	add_child(dungeon)
	# A new isolated cell, out of reach of the current overworld geometry.
	var dungeon_origin:float=1800.0
	if is_instance_valid(game.terrain_surface):
		dungeon_origin=maxf(dungeon_origin,float(game.terrain_surface.map_world_half)+776.0)
	dungeon.position = Vector3(dungeon_origin + float(run_number % 30) * 65.0, 0.0, dungeon_origin)
	var checkpoint: int = int(floor_checkpoints.get(str(active_info["id"]), 1))
	dungeon.setup(str(active_info["id"]), int(active_info["quality"]), hero, checkpoint, broken_props.get(str(active_info["id"]), []), world_sites.sites.has(site_id))
	dungeon.chest_selected.connect(_on_chest_selected)
	dungeon.stairs_selected.connect(_on_stairs_selected)
	dungeon.bonus_selected.connect(_on_bonus_selected)
	dungeon.prop_broken.connect(_on_prop_broken)
	dungeon.floor_changed.connect(_on_floor_changed)
	dungeon.completed.connect(_on_dungeon_completed)
	active_instance = dungeon
	hero.global_position = dungeon.hero_spawn_point()
	hero.velocity = Vector3.ZERO
	action_button.visible = false
	if game.hud != null:
		game.hud.toast("Dungeon entered. Defeat guardians and open the treasure chest.")

func _on_chest_selected(instance: Node3D) -> void:
	if instance != active_instance or hero == null or dimmer.visible:
		return
	if not active_instance.can_claim_chest() and not active_instance.can_advance_floor():
		if game.hud != null:
			game.hud.toast("%d guardian(s) remain before the exit unlocks." % int(active_instance.guards_remaining))
		return
	if _flat_distance(hero.global_position, active_instance.chest_world_position()) <= INTERACTION_RADIUS:
		_claim_chest()
	elif tap_to_approach:
		approaching_chest = true
		hero.move_to_interaction(active_instance.chest_world_position())
	elif game.hud != null:
		game.hud.toast("Walk to the dungeon exit before opening it.")

func _claim_chest() -> void:
	if active_instance == null or not is_instance_valid(active_instance):
		return
	if not active_instance.can_claim_chest() and not active_instance.can_advance_floor():
		return
	if active_instance.current_floor < active_instance.floor_count:
		active_instance.advance_floor()
	else:
		active_instance.claim_chest()

func _on_stairs_selected(instance: Node3D) -> void:
	if instance != active_instance or hero == null:
		return
	if _flat_distance(hero.global_position, active_instance.chest_world_position()) <= INTERACTION_RADIUS:
		_claim_chest()
	elif active_instance.can_advance_floor() and tap_to_approach:
		approaching_chest = true
		hero.move_to_interaction(active_instance.chest_world_position())
	elif game.hud != null:
		game.hud.toast("Walk to the stairs to advance.")

func _on_floor_changed(instance: Node3D, floor_number: int, floor_count: int) -> void:
	if instance != active_instance:
		return
	floor_checkpoints[str(active_info.get("id", ""))] = floor_number
	_save_clears()
	if game.hud != null:
		game.hud.toast("Floor %d/%d — enemies grow stronger, rewards improve." % [floor_number, floor_count])

## Saved immediately so exiting and re-entering a checkpoint cannot
## regenerate the same gold-bearing barrel indefinitely.
func _on_prop_broken(instance: Node3D, prop_id: String, reward: Dictionary) -> void:
	if instance != active_instance or active_instance == null:
		return
	var dungeon_id: String = str(active_info.get("id", ""))
	if world_sites.sites.has(dungeon_id):
		return # Site rewards await crash-safe delivery.
	var broken: Array = broken_props.get(dungeon_id, [])
	if prop_id in broken:
		return
	broken.append(prop_id)
	broken_props[dungeon_id] = broken
	_apply_reward(reward)
	_save_clears()
	if game != null and game.hud != null:
		game.hud.record_loot("coins", int(reward.get("coins", 0)))

func _on_bonus_selected(instance: Node3D, id: int) -> void:
	if instance != active_instance or hero == null:
		return
	_claim_bonus(id)

func _claim_bonus(id: int) -> void:
	if active_instance == null or not is_instance_valid(active_instance):
		return
	if world_sites.sites.has(str(active_info.get("id", ""))):
		return
	var reward: Dictionary = active_instance.claim_bonus(id)
	if reward.is_empty():
		return
	_apply_reward(reward)
	if game.hud != null:
		game.hud.toast("Bonus cache: +%d coins and crafting supplies" % int(reward.get("coins", 0)))

func _on_dungeon_completed(instance: Node3D, reward: Dictionary) -> void:
	if instance != active_instance or game == null:
		return
	var tier: int = int(active_info.get("quality", 0))
	if world_sites.sites.has(str(active_info.get("id", ""))):
		_exit_current(true, false)
		if game.hud != null:
			game.hud.toast("Goblin mineshaft cleared.")
		return
	_apply_reward(reward)
	_exit_current(true, false)
	if game.hud != null:
		game.hud.toast("%s cleared! +%d coins • %d XP • new crafting loot" % [RARITY.quality_name(tier), int(reward.get("coins", 0)), int(reward.get("xp", 0))])

func _apply_reward(reward: Dictionary) -> void:
	if game == null:
		return
	# Money belongs to the wallet, not the weighted backpack.
	var pocket: Dictionary = game.inventory
	pocket["coins"] = int(pocket.get("coins", 0)) + maxi(0, int(reward.get("coins", 0)))
	var currency_drops: Dictionary = reward.get("currencies", {})
	for currency_id in ["copper", "silver", "gold", "gems"]:
		if currency_drops.has(currency_id):
			pocket[currency_id] = int(pocket.get(currency_id, 0)) + maxi(0, int(currency_drops[currency_id]))
	game.experience += maxi(0, int(reward.get("xp", 0)))
	# Dungeon rewards used to bypass grant_item and could permanently exceed
	# carry capacity. Preserve what does not fit in the existing overflow stash.
	var overflow_before: int = 0
	for pending in game.overflow_loot.values():
		overflow_before += maxi(0, int(pending))
	var materials: Dictionary = reward.get("materials", {})
	for item_id in materials:
		game.grant_item(str(item_id), maxi(0, int(materials[item_id])), true)
	for book in reward.get("books", []):
		var id: String = str(book)
		if id != "":
			game.grant_item(id, 1, true)
	# Retain compatibility if an older reward object is supplied by an extension.
	var legacy: String = str(reward.get("item", ""))
	if legacy != "":
		game.grant_item(legacy, maxi(0, int(reward.get("amount", 0))), true)
	var overflow_after: int = 0
	for pending in game.overflow_loot.values():
		overflow_after += maxi(0, int(pending))
	if overflow_after > overflow_before and game.hud != null:
		game.hud.toast("%d dungeon loot items stored safely; free bag space to claim them." % (overflow_after - overflow_before))
	game._save()
	game._refresh_menu()

func _exit_current(succeeded: bool, due_to_death: bool = false) -> void:
	if active_instance == null:
		return
	var cleared_id: String = str(active_info.get("id", ""))
	if succeeded:
		if world_sites.sites.has(cleared_id):
			world_sites.transition(cleared_id, "cleared")
		else:
			completed_ids[cleared_id] = true
		floor_checkpoints.erase(cleared_id)
		broken_props.erase(cleared_id)
		_save_clears()
		if not world_sites.sites.has(cleared_id):
			_remove_entrance(cleared_id)
	hero.stop_interaction_move()
	hero.interaction_locked = false
	if game != null and game.hud != null:
		game.hud._reset_touch()
	if not due_to_death:
		hero.global_position = return_position
	hero.velocity = Vector3.ZERO
	if is_instance_valid(active_instance):
		active_instance.queue_free()
	active_instance = null
	chosen_portal = null
	approaching_chest = false
	leave_button.visible = false
	progress_label.visible = false
	action_button.visible = false
	action_button.disabled = false
	active_bonus_id = -1
	if due_to_death and game.hud != null:
		game.hud.toast("Dungeon attempt failed; entrance remains available.")
	active_info = {}

func _leave_pressed() -> void:
	if active_instance != null:
		_exit_current(false, false)
		if game.hud != null:
			game.hud.toast("Left dungeon. Entrance is still available.")

func _remove_entrance(id: String) -> void:
	if not entrances.has(id):
		return
	var portal = entrances[id]
	if approaching_portal == portal:
		approaching_portal = null
		if hero != null:
			hero.stop_interaction_move()
	if nearest_portal == portal:
		nearest_portal = null
	if chosen_portal == portal:
		_cancel_dialog()
	if is_instance_valid(portal):
		portal.queue_free()
	entrances.erase(id)

func _load_clears() -> void:
	var source := save_path
	if not FileAccess.file_exists(source) and FileAccess.file_exists(save_path + ".bak"):
		source = save_path + ".bak"
	if not FileAccess.file_exists(source):
		if FileAccess.file_exists(save_path + ".tmp"):
			world_site_save_valid = false
			push_error("Interrupted dungeon save has no committed file or backup")
		return
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(source))
	if not (parsed is Dictionary):
		push_error("Invalid dungeon save; refusing to overwrite it")
		world_site_save_valid = false
		return
	if int(parsed.get("version", 0)) not in [0, 1, 2, 3, 4]:
		push_error("Unsupported dungeon save version; refusing to overwrite it")
		world_site_save_valid = false
		return
	if parsed.has("world_sites") and not world_sites.import_state(parsed["world_sites"]):
		push_error("Invalid world site save; refusing to overwrite it")
		world_site_save_valid = false
	var saved_progress: Variant = parsed.get("checkpoints", {})
	if saved_progress is Dictionary:
		floor_checkpoints = saved_progress.duplicate()
	var saved_breakables: Variant = parsed.get("broken_props", {})
	if saved_breakables is Dictionary:
		broken_props = saved_breakables.duplicate(true)
	var saved: Variant = parsed.get("completed", [])
	if saved is Array:
		for entry in saved:
			completed_ids[str(entry)] = true

func _save_clears() -> bool:
	if not world_site_save_valid:
		return false
	var tmp := save_path + ".tmp"
	var file: FileAccess = FileAccess.open(tmp, FileAccess.WRITE)
	if file == null:
		push_error("Cannot write dungeon save temporary file")
		return false
	file.store_string(JSON.stringify({"version": 4, "completed": completed_ids.keys(), "checkpoints": floor_checkpoints, "broken_props": broken_props, "world_sites": world_sites.export_state()}))
	file.flush()
	var error := file.get_error()
	file.close()
	if error != OK:
		push_error("Cannot flush dungeon save")
		return false
	var target := ProjectSettings.globalize_path(save_path)
	if FileAccess.file_exists(save_path):
		var backup_error := DirAccess.copy_absolute(target, ProjectSettings.globalize_path(save_path + ".bak"))
		if backup_error != OK:
			push_error("Cannot back up dungeon save")
			return false
	var rename_error := DirAccess.rename_absolute(ProjectSettings.globalize_path(tmp), target)
	if rename_error != OK:
		push_error("Cannot replace dungeon save; previous save remains available")
		return false
	return true

func _build_interface() -> void:
	interface_layer = CanvasLayer.new()
	interface_layer.layer = 22
	add_child(interface_layer)
	var screen := Control.new()
	screen.name = "DungeonUI"
	screen.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	screen.mouse_filter = Control.MOUSE_FILTER_IGNORE
	interface_layer.add_child(screen)
	screen.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	action_button = THEME.button("ENTER DUNGEON", "door_front", RARITY.color(RARITY.RARE))
	PIXEL_SKIN.apply_button(action_button, "wood")
	screen.add_child(action_button)
	# Was far right (65.5–96% of screen). Centre horizontally and keep
	# the prompt above XP, below the top-centre quest/combat notices.
	_layout(action_button, 0.375, 0.600, 0.625, 0.702)
	action_button.add_theme_font_size_override("font_size", 20)
	action_button.tooltip_text = "Inspect and enter this dungeon"
	action_button.visible = false
	action_button.pressed.connect(_on_action_pressed)
	leave_button = THEME.button("LEAVE", "arrow_back", Color("b07b70"))
	PIXEL_SKIN.apply_button(leave_button, "red")
	screen.add_child(leave_button)
	_layout(leave_button, 0.815, 0.280, 0.964, 0.380)
	leave_button.visible = false
	leave_button.pressed.connect(_leave_pressed)
	progress_label = THEME.label("", 19)
	progress_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	screen.add_child(progress_label)
	_layout(progress_label, 0.240, 0.195, 0.625, 0.26)
	progress_label.visible = false
	dimmer = ColorRect.new()
	dimmer.color = Color(0.01, 0.02, 0.04, 0.77)
	dimmer.mouse_filter = Control.MOUSE_FILTER_STOP
	screen.add_child(dimmer)
	dimmer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dimmer.visible = false
	var panel := PanelContainer.new()
	panel.name = "DungeonConfirmPanel"
	panel.add_theme_stylebox_override("panel", PIXEL_SKIN.modal_panel())
	dimmer.add_child(panel)
	_layout(panel, 0.24, 0.19, 0.76, 0.81)
	var margins := MarginContainer.new()
	margins.name = "DungeonConfirmMargins"
	for side in ["left", "right", "top", "bottom"]:
		margins.add_theme_constant_override("margin_" + side, 17)
	panel.add_child(margins)
	var stack := VBoxContainer.new()
	stack.name = "DungeonConfirmContent"
	stack.add_theme_constant_override("separation", 11)
	margins.add_child(stack)
	dialog_badge = THEME.label("✦  DUNGEON PORTAL  ✦", 18, PIXEL_SKIN.GOLD)
	dialog_badge.name = "DungeonRarity"
	dialog_badge.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	stack.add_child(dialog_badge)
	dialog_title = THEME.label("DUNGEON", 29, PIXEL_SKIN.CREAM)
	dialog_title.name = "DungeonName"
	dialog_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	stack.add_child(dialog_title)
	var divider := ColorRect.new()
	divider.name = "GoldDivider"
	divider.color = Color(0.87, 0.67, 0.37, 0.62)
	divider.custom_minimum_size.y = 2
	divider.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stack.add_child(divider)
	var summary := PanelContainer.new()
	summary.name = "DungeonSummary"
	summary.add_theme_stylebox_override("panel", PIXEL_SKIN.modal_section())
	stack.add_child(summary)
	dialog_stats = THEME.label("1 FLOOR  •  REWARD BONUS ×1.00", 20, PIXEL_SKIN.CREAM)
	dialog_stats.name = "DungeonStats"
	dialog_stats.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	dialog_stats.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	dialog_stats.custom_minimum_size.y = 74
	summary.add_child(dialog_stats)
	dialog_message = THEME.label("Defeat guardians to earn the final reward.", 17, PIXEL_SKIN.CREAM)
	dialog_message.name = "DungeonInstructions"
	dialog_message.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	dialog_message.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	dialog_message.custom_minimum_size.y = 65
	stack.add_child(dialog_message)
	var actions := HBoxContainer.new()
	actions.name = "DungeonDecisionButtons"
	actions.alignment = BoxContainer.ALIGNMENT_CENTER
	actions.add_theme_constant_override("separation", 15)
	stack.add_child(actions)
	confirm_button = THEME.button("YES  •  ENTER", "check_circle", RARITY.color(RARITY.RARE))
	confirm_button.name = "DungeonConfirmEnter"
	PIXEL_SKIN.apply_translucent_button(confirm_button, "green")
	confirm_button.custom_minimum_size = Vector2(178, 59)
	confirm_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	confirm_button.focus_mode = Control.FOCUS_ALL
	actions.add_child(confirm_button)
	confirm_button.pressed.connect(_enter_confirmed)
	decline_button = THEME.button("NO  •  STAY", "cancel", Color("b9a29b"))
	decline_button.name = "DungeonConfirmStay"
	PIXEL_SKIN.apply_translucent_button(decline_button, "red")
	decline_button.custom_minimum_size = Vector2(178, 59)
	decline_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	decline_button.focus_mode = Control.FOCUS_ALL
	actions.add_child(decline_button)
	decline_button.pressed.connect(_cancel_dialog)

func _layout(control: Control, left: float, top: float, right: float, bottom: float) -> void:
	control.anchor_left = left
	control.anchor_top = top
	control.anchor_right = right
	control.anchor_bottom = bottom
	control.offset_left = 0.0
	control.offset_top = 0.0
	control.offset_right = 0.0
	control.offset_bottom = 0.0

func _unhandled_input(event: InputEvent) -> void:
	if dimmer != null and dimmer.visible and event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
		_cancel_dialog()
		get_viewport().set_input_as_handled()

func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST or what == NOTIFICATION_APPLICATION_PAUSED:
		_save_clears()
