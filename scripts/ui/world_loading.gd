extends CanvasLayer
## Full-screen, low-overhead world generation scene for Android.
## Supports real cancellation before the generated world is revealed.
const GAME_SCENE: String = "res://scenes/main.tscn"
const TITLE_SCENE: String = "res://scenes/ui/title_screen.tscn"
const SCENERY: String = "res://assets/ui/title/title_background_clean.png"
const FALLBACK_SCENERY: String = "res://assets/ui/title/title_backdrop.svg"
const CREST: String = "res://assets/ui/title/outpost_loading_logo.png"
const READY_PAUSE_FRAMES: int = 2
const RESTORE_BOOT=preload("res://scripts/debug/native_startup_trace.gd")

var _progress: ProgressBar
var _stage: Label
var _detail: Label
var _cancel_button: Button
var _loaded_world: Node3D
var _started: bool = false
var _cancel_requested: bool = false

func _ready() -> void:
	# The title uses temporary artboard aspect scaling. Loading and world
	# must use the whole landscape window, including extra-wide Androids.
	get_tree().root.content_scale_aspect = Window.CONTENT_SCALE_ASPECT_EXPAND
	layer = 100
	_build_screen()
	call_deferred("_begin_world_generation")

func _build_screen() -> void:
	var page := Control.new()
	page.name = "LoadingArtboard"
	page.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	page.mouse_filter = Control.MOUSE_FILTER_STOP
	page.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	add_child(page)

	var ground := ColorRect.new()
	ground.color = Color("171c2d")
	ground.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	ground.mouse_filter = Control.MOUSE_FILTER_IGNORE
	page.add_child(ground)

	var background_path: String = SCENERY if ResourceLoader.exists(SCENERY) else FALLBACK_SCENERY
	if ResourceLoader.exists(background_path):
		var scenic := TextureRect.new()
		scenic.name = "Landscape"
		scenic.texture = load(background_path) as Texture2D
		scenic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		scenic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		scenic.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		scenic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		scenic.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		page.add_child(scenic)

	# The backdrop must remain completely visible: no dusk tint, no modal
	# frame, no rectangular texture behind the independent transparent logo.
	# CenterContainer retains the responsive landscape/ultrawide positioning.
	var middle := CenterContainer.new()
	middle.name = "LoadingCenter"
	middle.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	middle.mouse_filter = Control.MOUSE_FILTER_IGNORE
	page.add_child(middle)
	var column := VBoxContainer.new()
	column.name = "LoadingStack"
	column.custom_minimum_size = Vector2(530, 0)
	column.add_theme_constant_override("separation", 12)
	column.alignment = BoxContainer.ALIGNMENT_CENTER
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	middle.add_child(column)

	var crest := TextureRect.new()
	crest.name = "OutpostLoadingCrest"
	crest.custom_minimum_size = Vector2(370, 277)
	crest.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	crest.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	crest.mouse_filter = Control.MOUSE_FILTER_IGNORE
	crest.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	crest.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	if ResourceLoader.exists(CREST):
		crest.texture = load(CREST) as Texture2D
	column.add_child(crest)

	_stage = Label.new()
	_stage.name = "WorldGenerationStage"
	_stage.text = "Preparing your adventure..."
	_stage.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_stage.add_theme_font_size_override("font_size", 24)
	_stage.add_theme_color_override("font_color", Color("ffe0a3"))
	_stage.add_theme_color_override("font_outline_color", Color("221a29"))
	_stage.add_theme_constant_override("outline_size", 4)
	column.add_child(_stage)

	_progress = ProgressBar.new()
	_progress.name = "WorldGenerationProgress"
	_progress.min_value = 0
	_progress.max_value = 100
	_progress.value = 0
	_progress.custom_minimum_size = Vector2(500, 27)
	_progress.show_percentage = false
	_progress.mouse_filter = Control.MOUSE_FILTER_IGNORE
	# The slim progress rail is the only colored backing in this overlay.
	var rail := StyleBoxFlat.new()
	rail.bg_color = Color(0.16, 0.09, 0.08, 0.64)
	rail.border_color = Color("e2ad64")
	rail.set_border_width_all(2)
	rail.set_corner_radius_all(6)
	var filled := StyleBoxFlat.new()
	filled.bg_color = Color("f0c16e")
	filled.set_corner_radius_all(5)
	_progress.add_theme_stylebox_override("background", rail)
	_progress.add_theme_stylebox_override("fill", filled)
	column.add_child(_progress)

	_detail = Label.new()
	_detail.name = "ProgressDetail"
	_detail.text = "Preparing terrain... 0%"
	_detail.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_detail.add_theme_font_size_override("font_size", 18)
	_detail.add_theme_color_override("font_color", Color("fff1d5"))
	_detail.add_theme_color_override("font_outline_color", Color("211a28"))
	_detail.add_theme_constant_override("outline_size", 3)
	column.add_child(_detail)

	_cancel_button = Button.new()
	_cancel_button.name = "CancelLoading"
	_cancel_button.text = "CANCEL  •  RETURN TO TITLE"
	_cancel_button.custom_minimum_size = Vector2(310, 48)
	_cancel_button.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_cancel_button.flat = true
	# Keep Android cancellation available without introducing another box.
	for state in ["normal", "hover", "pressed", "focus", "disabled"]:
		_cancel_button.add_theme_stylebox_override(state, StyleBoxEmpty.new())
	_cancel_button.add_theme_font_size_override("font_size", 15)
	_cancel_button.add_theme_color_override("font_color", Color("ffe7bf"))
	_cancel_button.add_theme_color_override("font_hover_color", Color("ffffff"))
	_cancel_button.add_theme_color_override("font_pressed_color", Color("f0c16e"))
	_cancel_button.add_theme_color_override("font_disabled_color", Color("afaa9e"))
	_cancel_button.pressed.connect(_cancel_to_title)
	column.add_child(_cancel_button)

func _cancel_to_title() -> void:
	if _cancel_requested or (_progress != null and _progress.value >= 100.0):
		return
	_cancel_requested = true
	_cancel_button.disabled = true
	_stage.text = "Returning to title..."
	# The world is added as a hidden root child. Do not strand it when the
	# loader is cancelled halfway through terrain streaming on Android.
	if is_instance_valid(_loaded_world):
		_loaded_world.queue_free()
		_loaded_world = null
	if get_tree().root.has_meta("outpost_defer_world_generation"):
		get_tree().root.remove_meta("outpost_defer_world_generation")
	for key in ["outpost_new_adventure", "outpost_lan_mode", "outpost_lan_ip", "outpost_lan_name"]:
		if get_tree().root.has_meta(key):
			get_tree().root.remove_meta(key)
	if bool(get_tree().root.get_meta("outpost_classic_restoration",false)):
		get_tree().root.remove_meta("outpost_classic_restoration")
		get_tree().change_scene_to_file("res://scenes/ui/native_outpost_title.tscn")
	else:
		get_tree().change_scene_to_file(TITLE_SCENE)

func _begin_world_generation() -> void:
	if _started or _cancel_requested:
		return
	_started = true
	var restoration:=bool(get_tree().root.get_meta("outpost_classic_restoration",false))
	if restoration: RESTORE_BOOT.begin()
	await get_tree().process_frame
	if _cancel_requested or not is_inside_tree():
		return
	await get_tree().process_frame
	if _cancel_requested or not is_inside_tree():
		return
	if restoration:
		if DisplayServer.get_name()!="headless": await RenderingServer.frame_post_draw
		if _cancel_requested or not is_inside_tree(): return
		RESTORE_BOOT.mark("classic loading painted")
	_stage.text = "Setting up your camp..."
	_progress.value = 5.0
	_detail.text = "Building your outpost..."
	if restoration: RESTORE_BOOT.mark("classic scene load begin")
	var packed: PackedScene = load(GAME_SCENE)
	if restoration: RESTORE_BOOT.mark("classic scene load complete")
	if _cancel_requested or not is_inside_tree():
		return
	if packed == null:
		_stage.text = "Couldn't load the world"
		_detail.text = "Return to title and try again."
		return
	if restoration: RESTORE_BOOT.mark("classic instantiate begin")
	_loaded_world = packed.instantiate() as Node3D
	if restoration: RESTORE_BOOT.mark("classic instantiate complete")
	if _loaded_world == null:
		_stage.text = "Couldn't create the world"
		return
	_loaded_world.visible = false
	get_tree().root.set_meta("outpost_defer_world_generation", true)
	if restoration: RESTORE_BOOT.mark("classic ready begin")
	get_tree().root.add_child(_loaded_world)
	if restoration: RESTORE_BOOT.mark("classic ready complete")
	get_tree().root.remove_meta("outpost_defer_world_generation")
	if _cancel_requested or not is_inside_tree():
		return

	var terrain: Node = _loaded_world.get_node_or_null("VoxelAtmosphere")
	if terrain != null and terrain.has_method("initial_generation_complete"):
		var last_reported:=-1
		while is_instance_valid(terrain) and not terrain.initial_generation_complete():
			if _cancel_requested or not is_inside_tree():
				return
			var ratio: float = clampf(float(terrain.initial_generation_progress()), 0.0, 1.0)
			var bucket:=floori(ratio*4.0)
			if restoration and bucket!=last_reported:
				RESTORE_BOOT.mark("classic terrain progress %d%%"%roundi(ratio*100.0))
				last_reported=bucket
			_progress.value = 10.0 + ratio * 88.0
			_stage.text = "Generating your world..."
			_detail.text = "Building terrain and paths  •  %d%%" % int(roundf(ratio * 100.0))
			await get_tree().process_frame
	else:
		_stage.text = "Preparing your first steps..."
		await get_tree().process_frame

	# Initial island meshes alone do not mean Continue is playable. The
	# restored adventure can still be admitting its saved cave/mainland
	# destination, or the first beach spawn. Keep the existing loading
	# page visible and cancellable until that actual arrival completes.
	if restoration and is_instance_valid(terrain):
		var mainland:Variant=terrain.get("continental_world")
		if is_instance_valid(mainland) and mainland.pending_teleport.is_finite():
			RESTORE_BOOT.mark("classic destination admission begin")
			_progress.value=98.0
			while is_instance_valid(mainland) and mainland.pending_teleport.is_finite():
				if _cancel_requested or not is_inside_tree(): return
				_stage.text="Preparing your arrival..."
				_detail.text=mainland.arrival_status()
				await get_tree().process_frame
			if _cancel_requested or not is_inside_tree(): return
			RESTORE_BOOT.mark("classic destination admitted")
	if _cancel_requested or not is_inside_tree():
		return
	_progress.value = 100.0
	_cancel_button.disabled = true
	_stage.text = "Welcome to Outpost!"
	_detail.text = "Your adventure is ready."
	for i in range(READY_PAUSE_FRAMES):
		await get_tree().process_frame
		if _cancel_requested or not is_inside_tree():
			return
	if not is_instance_valid(_loaded_world):
		push_error("Outpost loading: world disappeared before reveal")
		return
	_loaded_world.visible = true
	get_tree().current_scene = _loaded_world
	if restoration: RESTORE_BOOT.mark("classic world revealed")
	queue_free()
