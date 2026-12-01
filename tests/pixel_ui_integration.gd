extends SceneTree
## Combined title/voxel UI smoke: PNG import, nine-slice styles and actual
## Touch controls and timed station crafting through the collected-item receipt.
var failed: int = 0

func _initialize() -> void:
	call_deferred("_run")

func verify(ok: bool, message: String) -> void:
	if ok:
		print("PASS PIXEL UI: " + message)
	else:
		failed += 1
		push_error("FAIL PIXEL UI: " + message)

func _run() -> void:
	const FRAMES: Array[String] = ["dark_wood_panel", "item_card", "parchment_panel", "toast_card", "transparent_wood_frame"]
	const BUTTONS: Array[String] = ["green_normal", "red_normal", "wood_normal", "wood_pressed"]
	const ICONS: Array[String] = ["attack", "bag", "craft", "gather", "heal"]
	for frame_id in FRAMES:
		var path: String = "res://assets/ui/frames/" + frame_id + ".png"
		var tex: Texture2D = load(path) as Texture2D
		verify(tex != null and tex.get_size() == Vector2(128, 128), "128x128 imported frame: " + frame_id)
	for button_id in BUTTONS:
		var path: String = "res://assets/ui/buttons/" + button_id + ".png"
		var tex: Texture2D = load(path) as Texture2D
		verify(tex != null and tex.get_size() == Vector2(192, 64), "192x64 button graphic: " + button_id)
	for icon_id in ICONS:
		var path: String = "res://assets/ui/icons/" + icon_id + ".png"
		var tex: Texture2D = load(path) as Texture2D
		verify(tex != null and tex.get_size() == Vector2(128, 128), "128x128 transparent action icon: " + icon_id)
	var skin = load("res://scripts/ui/outpost_skin.gd")
	for style_id in ["frame", "parchment", "wood", "inset", "toast", "item"]:
		var nine: StyleBox = skin.box(style_id)
		verify(nine is StyleBoxTexture and nine.texture != null, "Nine-slice texture applied: " + style_id)
		if nine is StyleBoxTexture:
			verify(is_equal_approx(nine.texture_margin_left, 16.0), "Panel protects original 16px border: " + style_id)
	var test_button := Button.new()
	skin.apply_button(test_button, "wood")
	verify(test_button.get_theme_stylebox("normal") is StyleBoxTexture, "Wood normal button has graphic")
	verify(test_button.get_theme_stylebox("pressed") is StyleBoxTexture, "Wood pressed button has graphic")
	var image: Texture2D = (test_button.get_theme_stylebox("pressed") as StyleBoxTexture).texture
	verify(image != null and image.resource_path.ends_with("wood_pressed.png"), "Pressed state uses the separate pressed PNG")
	test_button.queue_free()
	var selected_tab := Button.new()
	skin.apply_button(selected_tab, "wood_selected")
	var selected_style: StyleBox = selected_tab.get_theme_stylebox("normal")
	verify(selected_style is StyleBoxTexture, "Selected station tab now uses a real unique frame")
	if selected_style is StyleBoxTexture:
		verify((selected_style as StyleBoxTexture).texture.resource_path.ends_with("transparent_wood_frame.png"), "Selected state is visually distinct from plain wood")
	selected_tab.queue_free()
	for state_id in ["ingredient_ready", "ingredient_missing"]:
		var state_asset: Texture2D = load("res://assets/ui/icons/" + state_id + ".svg") as Texture2D
		verify(state_asset != null and state_asset.get_size() == Vector2(48, 48), "Ingredient availability includes individual original icon: " + state_id)
	var game_scene: PackedScene = load("res://scenes/main.tscn")
	verify(game_scene != null, "Game scene remains valid")
	if game_scene == null:
		quit(1)
		return
	# Previous regression tests persist a saved spear in user://. Force a fresh
	# run using the title menu's existing one-shot flag; never delete real saves.
	root.set_meta("outpost_new_adventure", true)
	root.set_meta("outpost_input_mode", "touch")
	var game = game_scene.instantiate()
	root.add_child(game)
	await process_frame
	verify(int(game.inventory.get("spear", 0)) == 0, "Fresh test character starts without crafted unique gear")
	verify(game.hud != null and game.menu != null, "HUD and crafting interface both initialise")
	verify(game.hud.root.texture_filter == CanvasItem.TEXTURE_FILTER_NEAREST, "Game HUD samples PNG pixels without smoothing")
	verify(game.menu.shell.texture_filter == CanvasItem.TEXTURE_FILTER_NEAREST, "Craft UI samples panels without smoothing")
	var interact: Button = game.hud.root.get_node_or_null("Action_interact") as Button
	verify(interact != null, "Single large smart-interaction touch button exists")
	if interact != null:
		var interact_skin: StyleBox = interact.get_theme_stylebox("normal")
		# The approved medallion is a transparent circular texture, not a flat stylebox.
		var disabled_skin: StyleBox = interact.get_theme_stylebox("disabled")
		verify(interact_skin is StyleBoxTexture and (interact_skin as StyleBoxTexture).texture != null
			and disabled_skin is StyleBoxTexture and (disabled_skin as StyleBoxTexture).texture != null,
			"Smart action keeps circular gold-ring holder")
		var icon: TextureRect = interact.get_child(0) as TextureRect
		verify(icon != null and icon.texture != null, "Smart-interact button displays graphic icon")
		verify(interact.size.x >= 85 and interact.size.y >= 85, "Smart interaction is finger-sized")
	verify(game.hud.root.get_node_or_null("Action_attack") == null, "Redundant attack tile removed")
	var start_mode: String = str(game.menu.craft_step)
	verify(start_mode == "browse", "Crafting begins on recipe browser")
	game.hero.global_position = game.station_positions["workbench"] + Vector3(0, 0.35, 0)
	game.inventory["wood"] = 7
	game.inventory["stone"] = 5
	game.show_crafting()
	verify(game.menu.visible, "Crafting window opens")
	var frame: PanelContainer = game.menu.shell.get_child(1) as PanelContainer
	verify(frame != null and frame.get_theme_stylebox("panel") is StyleBoxFlat, "Craft modal uses contained, unified Outpost frame")
	verify(game.menu.title.text.contains("WOODWORK") and game.menu.station_badge.visible, "Craft title and independent station icon reflect interacted workbench")
	verify(game.menu.station_tabs.get_child_count() == 0 and not game.menu.craft_stage_strip.visible, "No extra station tabs or four useless progress cards")
	game.menu._recipe_change("spear")
	verify(game.menu.left_scroll.visible and game.menu.right_scroll.visible, "Albion-style recipe list and item details stay visible together")
	game.menu._craft_selected()
	verify(not game.crafting.is_empty(), "Single Craft tap begins timed station work")
	verify(game.menu.progress_bar != null and game.menu.progress_bar.get_theme_stylebox("fill") is StyleBoxFlat, "Craft progress has visible styled green fill")
	verify(int(game.inventory.get("wood", 0)) == 7, "Starting production does not prematurely consume ingredients")
	var duration := float(game.crafting.duration)
	game._update_crafting(duration * 0.5)
	verify(not game.crafting.is_empty() and int(game.inventory.get("spear", 0)) == 0, "Partial station work cannot grant equipment")
	verify(int(game.inventory.get("wood", 0)) == 7 and int(game.inventory.get("stone", 0)) == 5, "Partial station work preserves ingredients")
	game._update_crafting(duration * 0.5)
	game._update_crafting(duration)
	verify(game.crafting.is_empty(), "Craft action completes when all station work is done")
	verify(game.menu.completed_id == "spear", "Collect receipt displays the crafted result")
	verify(int(game.inventory.get("spear", 0)) == 1, "Exactly one spear enters inventory")
	verify(int(game.inventory.get("wood", 0)) == 4 and int(game.inventory.get("stone", 0)) == 3, "Inputs deducted exactly once")
	game.menu._clear_result()
	verify(int(game.inventory.get("spear", 0)) == 1, "Collect receipt acknowledgement never duplicates output")
	game.show_inventory()
	verify(game.menu.current_page == "bag", "Bag remains accessible")
	game.show_equipment()
	verify(game.menu.current_page == "equipment", "Equipment remains accessible")
	verify(game.is_equipped("spear"), "Original equipment loadout preserved")
	game.menu.close_page()
	verify(not game.menu.visible, "Closing UI returns to play")
	game.queue_free()
	await process_frame
	print("PIXEL UI RESULT: %d failure(s)." % failed)
	quit(0 if failed == 0 else 1)
