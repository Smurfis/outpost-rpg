extends CanvasLayer
## One shared orthographic view renders the actual streamed 3D world for both maps.
const MIN_ZOOM: float = 1.0
const MAX_ZOOM: float = 4.0
const MAX_VIEW_SIZE: float = 48.0
const MINIMAP_REFRESH_SECONDS: float = 0.12
const ROTATE_SPEED: float = 0.008
var game: Node
var screen: Control
var map_art: TextureRect
var map_viewport: SubViewport
var map_camera: Camera3D
var close_button: Button
var zoom: float = MIN_ZOOM
var map_yaw: float = 0.0
var fingers: Dictionary = {}
var mouse_dragging: bool = false
var refresh_elapsed: float = 0.0

func setup(game_ref: Node) -> void:
	game = game_ref
	layer = 40
	map_viewport = SubViewport.new()
	map_viewport.name = "VoxelMapViewport"
	var resolution: int = 256 if OS.has_feature("mobile") else 512
	map_viewport.size = Vector2i(resolution, resolution)
	map_viewport.world_3d = game.get_world_3d()
	map_viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
	map_viewport.audio_listener_enable_3d = false
	add_child(map_viewport)
	map_camera = Camera3D.new()
	map_camera.name = "VoxelMapCamera"
	map_camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	map_camera.far = 300.0
	map_viewport.add_child(map_camera)
	map_camera.current = true
	screen = Control.new()
	screen.name = "WorldMapScreen"
	add_child(screen)
	screen.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	screen.mouse_filter = Control.MOUSE_FILTER_STOP
	var shade := ColorRect.new()
	shade.color = Color("121c24")
	screen.add_child(shade)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	map_art = TextureRect.new()
	map_art.name = "IsometricMap"
	map_art.texture = map_viewport.get_texture()
	map_art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	map_art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	map_art.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	map_art.mouse_filter = Control.MOUSE_FILTER_IGNORE
	screen.add_child(map_art)
	map_art.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var heading := Label.new()
	heading.text = "WORLD MAP"
	heading.position = Vector2(32, 20)
	heading.add_theme_font_size_override("font_size", 26)
	heading.add_theme_color_override("font_color", Color("f2d599"))
	screen.add_child(heading)
	var legend := Label.new()
	legend.text = "Drag to rotate  •  Wheel / pinch to zoom  •  M / Esc to close"
	screen.add_child(legend)
	legend.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	legend.offset_left = 32
	legend.offset_top = -46
	legend.offset_right = 720
	legend.offset_bottom = -12
	legend.add_theme_font_size_override("font_size", 16)
	legend.add_theme_color_override("font_color", Color("f4e4c0"))
	close_button = Button.new()
	close_button.name = "CloseWorldMap"
	close_button.text = "CLOSE  ×"
	screen.add_child(close_button)
	close_button.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	close_button.offset_left = -135
	close_button.offset_top = 18
	close_button.offset_right = -24
	close_button.offset_bottom = 62
	close_button.pressed.connect(close_map)
	screen.hide()
	_update_camera()

func _process(delta: float) -> void:
	if game == null or not is_instance_valid(game.hero):
		return
	var dungeon = game.get_node_or_null("Dungeons")
	if dungeon != null and dungeon.active_instance != null:
		map_viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
		return
	if not is_open():
		map_yaw = game.camera_angle
	_update_camera()
	refresh_elapsed += delta
	if is_open() or refresh_elapsed >= MINIMAP_REFRESH_SECONDS:
		refresh_elapsed = 0.0
		map_viewport.render_target_update_mode = SubViewport.UPDATE_ONCE

func _update_camera() -> void:
	if map_camera == null or game == null or not is_instance_valid(game.hero):
		return
	var focus: Vector3 = game.hero.global_position + Vector3.UP * 0.6
	var horizontal: float = 55.0
	map_camera.global_position = focus + Vector3(sin(map_yaw) * horizontal, horizontal, cos(map_yaw) * horizontal)
	map_camera.look_at(focus, Vector3.UP)
	map_camera.size = MAX_VIEW_SIZE / zoom

func open_map() -> void:
	fingers.clear()
	map_yaw = game.camera_angle
	screen.show()
	_update_camera()
	map_viewport.render_target_update_mode = SubViewport.UPDATE_ONCE

func close_map() -> void:
	fingers.clear()
	mouse_dragging = false
	screen.hide()

func is_open() -> bool:
	return screen != null and screen.visible

func set_zoom(value: float) -> void:
	zoom = clampf(value, MIN_ZOOM, MAX_ZOOM)
	_update_camera()
	map_viewport.render_target_update_mode = SubViewport.UPDATE_ONCE

func rotate_map(horizontal_pixels: float) -> void:
	map_yaw -= horizontal_pixels * ROTATE_SPEED
	_update_camera()
	map_viewport.render_target_update_mode = SubViewport.UPDATE_ONCE

func _input(event: InputEvent) -> void:
	if not is_open():
		return
	if event is InputEventScreenTouch:
		if event.device == -1:
			return
		if event.pressed and close_button.get_global_rect().grow(5).has_point(event.position):
			game.hud.leave_ignore_synthetic_mouse_until = Time.get_ticks_msec() + 500
			close_map()
		elif event.pressed:
			fingers[event.index] = event.position
		else:
			fingers.erase(event.index)
		get_viewport().set_input_as_handled()
	elif event is InputEventScreenDrag and fingers.has(event.index):
		var old: Vector2 = fingers[event.index]
		if fingers.size() >= 2:
			for index in fingers:
				if index != event.index:
					var other: Vector2 = fingers[index]
					var previous_distance: float = old.distance_to(other)
					if previous_distance > 1.0:
						set_zoom(zoom * event.position.distance_to(other) / previous_distance)
					break
		else:
			rotate_map(event.position.x - old.x)
		fingers[event.index] = event.position
		get_viewport().set_input_as_handled()
	elif event is InputEventMouseButton:
		if event.device == -1:
			get_viewport().set_input_as_handled()
			return
		if event.button_index == MOUSE_BUTTON_LEFT and event.pressed and close_button.get_global_rect().grow(5).has_point(event.position):
			close_map()
		elif event.button_index == MOUSE_BUTTON_WHEEL_UP and event.pressed:
			set_zoom(zoom * 1.15)
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN and event.pressed:
			set_zoom(zoom / 1.15)
		elif event.button_index == MOUSE_BUTTON_LEFT:
			mouse_dragging = event.pressed
		get_viewport().set_input_as_handled()
	elif event is InputEventMouseMotion and mouse_dragging:
		rotate_map(event.relative.x)
		get_viewport().set_input_as_handled()
