extends Node
## Mouse and touch are adapters for the same range-checked gameplay actions.
const PICKER = preload("res://scripts/interaction/world_picker.gd")
const INSPECT = preload("res://scripts/interaction/inspection.gd")
const PATH = preload("res://scripts/navigation/crafting_station_path.gd")
const MARKER = preload("res://scripts/vfx/move_marker.gd")
const SKIN = preload("res://scripts/ui/outpost_skin.gd")
const REPATH_SECONDS: float = 0.35
var game
var desktop: bool = true
var target: Node3D
var navigating: bool = false
var destination := Vector3.ZERO
var route_age: float = 0.0
var stalled: float = 0.0
var stream_wait:float=0.0
var native_repath_wait:float=0.0
var last_position := Vector3.ZERO
var repath_left: float = 0.0
var hold_ground: bool = false
var rotating: bool = false
var ignore_mouse_until: int = 0
var hover_elapsed: float = 0.0
var inspected: Node3D
var tooltip: PanelContainer
var tooltip_label: Label
var highlight: MeshInstance3D
var focus_ring:MeshInstance3D
var aim_position := Vector3.ZERO
var aim_valid := false
const ORBIT_DRAG_THRESHOLD := 8.0
var gesture_button: int = 0
var gesture_start := Vector2.ZERO
var gesture_dragged := false
var gesture_started_over_ui := false
var build_pressed_ms := -1
const BUILD_WHEEL_HOLD_MS := 350

func orbit_button() -> MouseButton:
	return MOUSE_BUTTON_MIDDLE

func context_button() -> MouseButton:
	return MOUSE_BUTTON_RIGHT

func setup(ref: Node) -> void:
	game = ref
	if trace_movement:
		game.hero.interaction_move_stopping.connect(trace_route.bind("stop"))
	var preferred: String = str(get_tree().root.get_meta("outpost_input_mode", OS.get_environment("OUTPOST_INPUT_MODE")))
	desktop = not OS.has_feature("mobile") and OS.get_name()!="Android" and preferred!="touch"
	_build_inspection()
	game.hud.set_desktop_mode(desktop)

func set_desktop(value: bool) -> void:
	if OS.has_feature("mobile") or OS.get_name()=="Android": value=false
	if desktop == value:
		return
	desktop = value
	hold_ground = false
	rotating = false
	gesture_button = 0
	build_pressed_ms = -1
	if is_instance_valid(game.building): game.building.stop_mining()
	game.hud._reset_touch()
	game.hud.set_desktop_mode(desktop)
	hide_inspection()

func modal_open() -> bool:
	if game.has_method("travel_pending") and game.travel_pending(): return true
	if game.world_map != null and game.world_map.is_open():
		return true
	var hud = game.hud
	var dungeon = game.get_node_or_null("Dungeons")
	return hud.build_wheel_open() or (game.chat != null and game.chat.chat_open) or (game.menu != null and game.menu.visible) or (game.coop != null and game.coop.ui != null and game.coop.ui.visible) or hud.top_menu_open or hud.control_settings_panel.visible or hud.skill_detail_panel.visible or hud.leave_menu_panel.visible or (dungeon != null and dungeon.dimmer != null and dungeon.dimmer.visible) or game.hero.interaction_locked

func point_over_ui(point: Vector2) -> bool:
	return modal_open() or (is_instance_valid(game.hud) and game.hud._top_chrome_button_at(point)!=null) or _ui_at(get_tree().root, point)

func _ui_at(node: Node, point: Vector2) -> bool:
	if node == tooltip:
		return false
	if node is CanvasLayer and not node.visible:
		return false
	if node is SubViewport:
		return false
	if node is Control:
		if not node.is_visible_in_tree():
			return false
		if (node.mouse_filter != Control.MOUSE_FILTER_IGNORE or node.name in ["HeroStatusFrame", "PlayerPortrait", "QuestTracker", "WorldMinimap"]) and node.get_global_rect().has_point(point):
			return true
	for child in node.get_children():
		if _ui_at(child, point):
			return true
	return false

func _input(event: InputEvent) -> void:
	if game == null:
		return
	if event is InputEventKey and event.is_action("outpost_build") and not event.pressed and build_pressed_ms >= 0:
		var held := Time.get_ticks_msec() - build_pressed_ms >= BUILD_WHEEL_HOLD_MS
		build_pressed_ms = -1
		if not modal_open() and is_instance_valid(game.building):
			if held: game.hud.open_build_material_wheel()
			else: game.building.toggle_mode()
		get_viewport().set_input_as_handled()
		return
	if event is InputEventKey and event.is_action("outpost_block"):
		if not event.pressed:
			game.hero.blocking = false
		if not modal_open():
			if event.pressed and desktop and not event.echo and str(game.equipment.get("offhand", "")) == "shield":
				game.hero.blocking = true
			get_viewport().set_input_as_handled()
			return
	# Chat owns keyboard focus. Escape must close it rather than opening
	# other modals; gameplay shortcuts must never fire while typing.
	if game.chat != null and game.chat.chat_open and event is InputEventKey:
		if event.pressed and not event.echo and event.keycode == KEY_ESCAPE:
			game.chat.close_chat()
			get_viewport().set_input_as_handled()
		return
	if event is InputEventScreenTouch or event is InputEventScreenDrag:
		if event.device == -1:
			return # Godot's mouse-to-touch emulation must not enable mobile HUD.
		ignore_mouse_until = Time.get_ticks_msec() + 650
		set_desktop(false)
	elif event is InputEventMouse:
		# Android emits synthetic mouse input for some real screen taps. A
		# delayed compatibility event must never flip the phone back to PC UI.
		if OS.has_feature("mobile"):
			return
		if event.device == -1 or Time.get_ticks_msec() < ignore_mouse_until:
			get_viewport().set_input_as_handled()
			return
		if event is InputEventMouseButton or (event is InputEventMouseMotion and event.relative.length_squared() > 0):
			set_desktop(true)
	elif event is InputEventKey and event.pressed and not event.echo:
		if not OS.has_feature("mobile"):
			set_desktop(true)
		if event.is_action_pressed("outpost_cancel"):
			close_interface()
			get_viewport().set_input_as_handled()
			return
	# CODEX REVIEW: apply mining motion/release ONLY after the input-mode
	# and emulation filters above. Previously a rejected compatibility
	# mouse event could retarget or cancel a genuine desktop mining hold.
	# Accepted release still cancels even if the cursor is over the HUD.
	if desktop and is_instance_valid(game.building) and not game.building.mining_target.is_empty():
		if event is InputEventMouseMotion:
			game.building.mining_screen=event.position
		elif event is InputEventMouseButton and event.button_index==MOUSE_BUTTON_LEFT and not event.pressed:
			game.building.stop_mining("desktop_release")
	# Right click acts only on release; crossing the drag threshold makes it
	# an orbit gesture instead. Middle drag remains an alternative orbit.
	if event is InputEventMouseButton and event.button_index in [MOUSE_BUTTON_RIGHT, MOUSE_BUTTON_MIDDLE] and desktop and not OS.has_feature("mobile"):
		if event.pressed and not modal_open() and gesture_button == 0:
			gesture_button = event.button_index
			gesture_start = event.position
			gesture_started_over_ui = point_over_ui(event.position)
			gesture_dragged = false
			if is_instance_valid(game.building): game.building.stop_mining()
			hold_ground = false
			get_viewport().set_input_as_handled()
		elif not event.pressed and gesture_button == event.button_index:
			var click_context: bool = gesture_button == MOUSE_BUTTON_RIGHT and not gesture_dragged and not gesture_started_over_ui and not point_over_ui(event.position) and not modal_open()
			gesture_button = 0
			rotating = false
			if click_context and game.experimental_building_enabled and game.building!=null and game.building.enabled and get_tree().root.has_meta("outpost_classic_restoration"):
				game.building.update_preview(event.position)
				if not game.building.place_preview(): game.hud.toast("Cannot place: check materials, reach and space")
			elif click_context:
				var hit: Dictionary = PICKER.resolve(game, event.position)
				var clicked: Node3D = hit.get("target")
				if is_instance_valid(clicked):
					approach(clicked)
			get_viewport().set_input_as_handled()
		return
	# Releases must always clear gestures, including over UI or outside a modal.
	if event is InputEventMouseButton and not event.pressed:
		if event.button_index == MOUSE_BUTTON_LEFT:
			hold_ground = false
		elif event.button_index == orbit_button():
			rotating = false
	if event is InputEventMouseMotion and gesture_button != 0:
		if not modal_open() and (gesture_dragged or event.position.distance_to(gesture_start) >= ORBIT_DRAG_THRESHOLD):
			gesture_dragged = true
			rotating = true
			game.drag_camera(event.relative.x)
		get_viewport().set_input_as_handled()

func _unhandled_input(event: InputEvent) -> void:
	if game == null:
		return
	if event is InputEventKey and event.pressed and not event.echo:
		if modal_open():
			return
		if event.is_action_pressed("outpost_build") and game.experimental_building_enabled and game.building != null:
			if get_tree().root.has_meta("outpost_classic_restoration"):
				build_pressed_ms = Time.get_ticks_msec()
			else:
				game.building.set_enabled(not game.building.enabled)
				game.hud.toast("Building enabled" if game.building.enabled else "Building closed")
			get_viewport().set_input_as_handled()
			return
		if event.is_action_pressed("outpost_map"):
			game.toggle_world_map()
			get_viewport().set_input_as_handled()
			return
		if event.is_action_pressed("outpost_interact") and is_instance_valid(game.building) and game.building.enabled and get_tree().root.has_meta("outpost_classic_restoration"):
			game.hero.request_build_jump()
			get_viewport().set_input_as_handled()
			return
		var actions: Array[String] = ["ability_1", "ability_2", "ability_3", "potion", "food", "tool_cycle", "bag", "character", "skills", "focus", "interact"]
		for action in actions:
			if event.is_action_pressed("outpost_" + action):
				game.perform_action(action)
				get_viewport().set_input_as_handled()
				return
	if not desktop or modal_open():
		return
	if event is InputEventMouseButton and event.pressed:
		if point_over_ui(event.position):
			return
		match event.button_index:
			MOUSE_BUTTON_LEFT:
				if gesture_button != 0 or rotating:
					return
				if game.building != null and game.building.enabled:
					if get_tree().root.has_meta("outpost_classic_restoration"):
						game.building.break_at(event.position)
					else:
						game.building.update_preview(event.position)
						game.building.place_preview()
					get_viewport().set_input_as_handled()
					return
				if not rotating and gesture_button == 0:
					primary_at(event.position)
			MOUSE_BUTTON_WHEEL_UP:
				game.adjust_camera_zoom(-1.5)
			MOUSE_BUTTON_WHEEL_DOWN:
				game.adjust_camera_zoom(1.5)
		get_viewport().set_input_as_handled()

# Opt-in diagnostics. Keep raycasts, stack collection and formatting off the normal path.
var trace_movement := OS.get_environment("OUTPOST_TRACE_MOVEMENT") == "1"
var profile_mine_frames := OS.get_environment("OUTPOST_PROFILE_MINE") == "1"
var path_usec := 0
var _trace_view := ""
var _trace_waypoint := Vector3.INF

func trace_route(event: String) -> void:
	var h = game.hero
	var island = game.terrain_surface.archipelago if game.terrain_surface!=null else null
	var end_cell := Vector2i(floori(destination.x),floori(destination.z))
	var contacts := []
	for i in h.get_slide_collision_count():
		var contact = h.get_slide_collision(i)
		contacts.append([contact.get_collider().name,contact.get_position(),contact.get_normal()])
	var endpoint := {}
	if island != null and island.terrain != null:
		var floor_y: int = island.terrain.caves.floor_at(end_cell.x,end_cell.y)
		endpoint = {"floor":floor_y, "backing":island.terrain.is_solid(end_cell.x,floori(destination.y)-1,end_cell.y),
			"clearance":not island.terrain.is_solid(end_cell.x,floori(destination.y+0.1),end_cell.y),
			"chunk_loaded":island._loaded.has(island._cell_at(destination)),
			"visible_pick":PICKER.resolve(game,game.camera.unproject_position(destination)).get("position"),
			"view":Vector2i(island._region,island._sector)}
	print("ROUTE ",event," tick ",Engine.get_physics_frames()," destination ",destination," endpoint ",endpoint,
		" player ",h.position," waypoint ",h.interaction_target," left ",h.station_waypoints.size(),
		" contacts ",contacts," velocity ",h.velocity," recoil ",h.knockback_velocity," hp ",h.health,
		" keyboard ",Input.get_vector("outpost_left","outpost_right","outpost_up","outpost_down"),
		" stick ",game.hud.move_vector," modal ",modal_open()," age/stuck ",route_age,"/",stalled,
		" stack ",get_stack() if event=="stop" else [])

func primary_at(screen: Vector2, allow_hold: bool = true) -> bool:
	if point_over_ui(screen):
		return false
	var hit: Dictionary = PICKER.resolve(game, screen)
	if trace_movement:
		print("ROUTE click ",screen," ray hit ",hit)
	if hit.is_empty():
		cancel()
		return false
	var clicked: Node3D = hit.get("target")
	if clicked != null:
		# On touch, a resource/loot tap selects first. Interact or a
		# second tap starts the original approach/harvest route.
		if not desktop and bool(get_tree().root.get_meta("outpost_classic_restoration",false)) and not clicked.is_in_group("enemies") and not clicked.is_in_group("stations"):
			var kind:String=str(clicked.get_meta("world_kind",""))
			if clicked.is_in_group("resources") or kind in ["loot","pickup","breakable"]:
				if game.valid_interaction_focus() and game.interaction_focus==clicked: return approach(clicked)
				cancel()
				return game.set_interaction_focus(clicked)
		return approach(clicked)
	if (hit.normal as Vector3).y < 0.7:
		cancel()
		game.hud.toast("That surface cannot be reached.")
		return false
	var accepted: bool = move_to(hit.position)
	hold_ground = accepted and desktop and allow_hold
	return accepted

func move_to(point: Vector3) -> bool:
	if game.has_method("travel_pending") and game.travel_pending(): return false
	cancel()
	game.clear_interaction_focus()
	game.focus_target=null
	destination = point
	if not _plan(0.0):
		return false
	var marker = MARKER.new()
	game.add_child(marker)
	marker.global_position = point + Vector3.UP * 0.06
	return true

func approach(clicked: Node3D) -> bool:
	if game.has_method("travel_pending") and game.travel_pending(): return false
	# Holding Interact while walking to a selected tree must not reset the
	# same route every 220ms. Let the existing planner repath on movement.
	if navigating and is_instance_valid(target) and target==clicked and game.target_available(clicked):
		return true
	cancel()
	if not game.target_available(clicked):
		return false
	if clicked.is_in_group("enemies"): game.clear_interaction_focus()
	elif bool(get_tree().root.get_meta("outpost_classic_restoration",false)): game.set_interaction_focus(clicked)
	# Crafting stations already have a specialised proven A-star route that
	# stops outside their solid collider and opens the correct recipe window.
	# The generic world planner can reject dense camp geometry as unreachable.
	# Use the same station journey for both touch taps and desktop clicks.
	if clicked.is_in_group("stations") and not PATH.uses_native_route(game,game.hero.global_position,clicked.global_position):
		return game.visit_crafting_station(str(clicked.station_id))
	target = clicked
	if target.is_in_group("enemies"):
		game.focus_target = target
	else:
		game.focus_target = null
	destination = target.global_position
	if game.target_in_range(target):
		navigating = true
		return true
	return _plan(game.target_range(target))

func _plan(reach: float, retry_native:bool=false) -> bool:
	var started := Time.get_ticks_usec() if profile_mine_frames else 0
	var native:bool=retry_native or PATH.uses_native_route(game,game.hero.global_position,destination)
	var path: PackedVector3Array = PATH.plan_world(game, game.hero.global_position, destination, reach,native,target if is_instance_valid(target) else null)
	if profile_mine_frames:
		path_usec += Time.get_ticks_usec()-started
	if trace_movement:
		_trace_waypoint = Vector3.INF
		print("ROUTE plan to ",destination," waypoints ",path)
	if path.is_empty():
		if retry_native: return false
		cancel()
		game.hud.toast("No safe route to that location.")
		return false
	navigating = true
	last_position = game.hero.global_position
	repath_left = REPATH_SECONDS
	var precise_ground:=false
	var world:Variant=game.terrain_surface.get("continental_world") if is_instance_valid(game.terrain_surface) else null
	if not native and reach<=0.0 and not is_instance_valid(target) and is_instance_valid(world) and world.column_recovery!=null and world.column_recovery.active:
		precise_ground=world.column_recovery.ground_route_near_owner(world.world_position(game.hero.global_position),world.world_position(destination))
	game.hero.move_along_station_path(path,native,precise_ground)
	native_repath_wait=0.0
	stalled=0.0
	return true

func rebase_route(shift:Vector3)->void:
	if is_instance_valid(target) and target.is_queued_for_deletion():
		cancel()
		return
	if navigating or hold_ground:
		destination-=shift
		last_position-=shift
	if aim_valid: aim_position-=shift
	if _trace_waypoint.is_finite(): _trace_waypoint-=shift

func cancel() -> void:
	if trace_movement and navigating:
		trace_route("cancel before reset")
	target = null
	navigating = false
	hold_ground = false
	route_age = 0.0
	stalled = 0.0
	stream_wait=0.0
	native_repath_wait=0.0
	if game != null and game.hero != null:
		game.hero.stop_interaction_move()
		game.cancel_station_walk()

func _physics_process(delta: float) -> void:
	if game == null:
		return
	var manual: bool = Input.get_vector("outpost_left", "outpost_right", "outpost_up", "outpost_down").length() > 0.15 or game.hud.move_vector.length() > 0.15
	if modal_open() or manual:
		if navigating or hold_ground:
			cancel()
		return
	repath_left = maxf(0.0, repath_left - delta)
	if navigating:
		if trace_movement and game.terrain_surface != null and game.terrain_surface.archipelago != null:
			var island = game.terrain_surface.archipelago
			var view := str(island._sector,"/",island._region,"/",island._center)
			var waypoint: Vector3 = game.hero.interaction_target
			if view != _trace_view or waypoint != _trace_waypoint or (stalled < 0.5 and stalled+delta >= 0.5):
				_trace_view = view
				_trace_waypoint = waypoint
				trace_route("waypoint, view or stuck transition")
		route_age += delta
		if route_age > 22.0:
			_fail_route("route timeout")
			return
		if game.hero.native_path_blocked:
			native_repath_wait+=delta
			if native_repath_wait>8.0:
				_fail_route("native route invalidated or not ready")
				return
			if repath_left<=0.0:
				repath_left=REPATH_SECONDS
				if target!=null and not game.target_available(target):
					cancel()
					return
				if is_instance_valid(target): destination=target.global_position
				# Keep the existing destination and target while native
				# terrain is republished; never fall back to the sky grid.
				_plan(game.target_range(target) if is_instance_valid(target) else 0.0,true)
			return
		if target != null:
			if not game.target_available(target):
				cancel()
				return
			if game.target_in_range(target):
				game.hero.stop_interaction_move()
				if game.target_on_cooldown(target):
					return
				var arrived: Node3D = target
				var remaining: int = int(arrived.hits_left) if arrived.is_in_group("resources") else -1
				game.interact_target(arrived)
				if arrived.is_in_group("resources"):
					if not arrived.active or int(arrived.hits_left) == remaining:
						cancel()
				elif not arrived.is_in_group("enemies") or not game.target_available(arrived):
					cancel()
				return
			if target.global_position.distance_to(destination) > 1.0 and repath_left <= 0.0:
				destination = target.global_position
				if not _plan(game.target_range(target)):
					return
		if not game.hero.interaction_moving:
			if target != null:
				_fail_route("target approach ended outside interaction range")
			else:
				# A completed ground route must not carry its timeout and
				# streaming budget into the next independent ground command.
				navigating = false
				route_age=0.0
				stalled=0.0
				stream_wait=0.0
				native_repath_wait=0.0
		elif game.hero.global_position.distance_to(last_position) > 0.15:
			last_position = game.hero.global_position
			stalled = 0.0
			stream_wait=0.0
		else:
			var mainland:Variant=game.terrain_surface.get("continental_world") if is_instance_valid(game.terrain_surface) else null
			if is_instance_valid(mainland) and mainland.restoration_checkpoint and Engine.get_physics_frames()-mainland.movement_wait_frame<=1 and stream_wait<8.0:
				stream_wait+=delta
				return # Still subject to the overall route timeout.
			stalled += delta
			if stalled > 1.5:
				_fail_route("no physical progress for 1.5 seconds")
	if hold_ground and repath_left <= 0.0 and not rotating:
		var screen: Vector2 = get_viewport().get_mouse_position()
		if point_over_ui(screen):
			hold_ground = false
		else:
			var hit: Dictionary = PICKER.resolve(game, screen)
			if not hit.is_empty() and hit.get("target") == null and (hit.position as Vector3).distance_to(destination) > 1.0:
				primary_at(screen)
			repath_left = REPATH_SECONDS

func _fail_route(reason: String) -> void:
	if trace_movement:
		trace_route(reason)
	cancel()
	game.hud.toast("Movement stopped: destination is unreachable.")

func close_interface() -> void:
	if game.hud.build_wheel_open():
		game.hud.build_material_wheel.hide()
		return
	if is_instance_valid(game.building) and game.building.enabled and not modal_open():
		game.building.set_enabled(false)
		return
	if game.world_map != null and game.world_map.is_open():
		game.world_map.close_map()
		return
	cancel()
	game.focus_target = null
	game.clear_interaction_focus()
	hide_inspection()
	var hud = game.hud
	var dungeon = game.get_node_or_null("Dungeons")
	if dungeon != null and dungeon.dimmer != null and dungeon.dimmer.visible:
		dungeon._cancel_dialog()
	elif game.menu.visible:
		game.menu.close_page()
	elif hud.skill_detail_panel.visible:
		hud._close_skill_details()
	elif hud.control_settings_panel.visible:
		hud._close_control_settings()
	elif hud.leave_menu_panel.visible:
		hud._close_leave_menu()
	elif game.coop != null and game.coop.ui != null and game.coop.ui.visible:
		game.coop.ui.hide()
	else:
		hud._set_top_menu(not hud.top_menu_open)

func _build_inspection() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 30
	add_child(layer)
	tooltip = PanelContainer.new()
	tooltip.name = "SharedInspection"
	tooltip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tooltip.add_theme_stylebox_override("panel", SKIN.translucent_surface(false, false, true))
	layer.add_child(tooltip)
	tooltip_label = Label.new()
	tooltip_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tooltip_label.add_theme_font_size_override("font_size", 16)
	tooltip_label.add_theme_color_override("font_color", SKIN.CREAM)
	tooltip.add_child(tooltip_label)
	tooltip.hide()
	highlight = MeshInstance3D.new()
	var ring := TorusMesh.new()
	ring.inner_radius = 0.68
	ring.outer_radius = 0.71
	ring.rings = 4
	ring.ring_segments = 16
	highlight.mesh = ring
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(0.86, 0.72, 0.41, 0.55)
	highlight.material_override = mat
	game.add_child(highlight)
	highlight.hide()
	focus_ring=MeshInstance3D.new()
	focus_ring.name="ExplicitInteractionFocus"
	focus_ring.mesh=ring
	var focus_material:StandardMaterial3D=mat.duplicate()
	focus_material.albedo_color=Color("#ffe0a0")
	focus_ring.material_override=focus_material
	focus_ring.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	game.add_child(focus_ring)
	focus_ring.hide()

func inspect_at(screen: Vector2) -> void:
	if point_over_ui(screen):
		aim_valid = false
		hide_inspection()
		return
	var hit: Dictionary = PICKER.resolve(game, screen)
	aim_valid = not hit.is_empty()
	if aim_valid:
		aim_position = hit.position
	inspected = hit.get("target")
	if not is_instance_valid(inspected):
		hide_inspection()
		return
	var verb := "Interact"
	if inspected.is_in_group("stations"):
		verb = "Smelt" if str(inspected.station_id) == "forge" else "Craft"
	elif inspected.is_in_group("resources"):
		verb = "Chop" if inspected.kind == "wood" else "Mine" if inspected.kind in ["stone", "iron", "coal", "iron_ore"] else "Gather"
	elif inspected.is_in_group("enemies"):
		verb = "Attack"
	elif str(inspected.get_meta("world_kind", "")) == "chest":
		verb = "Open"
	elif str(inspected.get_meta("world_kind", "")) == "merchant":
		verb = "Trade"
	elif str(inspected.get_meta("world_kind", "")) == "npc":
		verb = "Talk"
	else:
		verb = str(inspected.get_meta("world_action", "Interact"))
	var hostile := inspected.is_in_group("enemies")
	var colour := Color("#ef6965") if hostile else Color("#f5d46d")
	var prefix := ("LMB " if hostile else "RMB ") if desktop else "Tap "
	show_tip(prefix + verb, game.camera.unproject_position(inspected.global_position + Vector3.UP), colour)
	(highlight.material_override as StandardMaterial3D).albedo_color = Color(colour,0.85)
	highlight.global_position = inspected.global_position + Vector3.UP * 0.07
	highlight.show()
	if desktop:
		Input.set_default_cursor_shape(Input.CURSOR_CROSS if inspected.is_in_group("enemies") else Input.CURSOR_POINTING_HAND)

func show_tip(message: String, screen: Vector2, colour: Color = SKIN.CREAM) -> void:
	tooltip_label.add_theme_color_override("font_color", colour)
	tooltip_label.text = message
	tooltip.reset_size()
	tooltip.position = (screen - Vector2(tooltip.size.x * 0.5, tooltip.size.y + 8.0)).clamp(Vector2(8, 8), get_viewport().get_visible_rect().size - tooltip.size - Vector2(8, 8))
	tooltip.show()

func hide_inspection() -> void:
	inspected = null
	if tooltip != null:
		tooltip.hide()
	if highlight != null:
		highlight.hide()
	Input.set_default_cursor_shape(Input.CURSOR_ARROW)

func _process(delta: float) -> void:
	if game == null:
		return
	if is_instance_valid(focus_ring):
		focus_ring.visible=not modal_open() and game.valid_interaction_focus() and not game.interaction_focus.is_in_group("resources")
		if focus_ring.visible: focus_ring.global_position=game.interaction_focus.global_position+Vector3.UP*0.07
	hover_elapsed += delta
	if modal_open():
		aim_valid = false
		hide_inspection()
	elif desktop and hover_elapsed >= 0.10:
		hover_elapsed = 0.0
		if game.building != null and game.building.enabled:
			hide_inspection()
			game.building.update_preview(get_viewport().get_mouse_position())
		else:
			inspect_at(get_viewport().get_mouse_position())
	elif not desktop and is_instance_valid(inspected) and not inspected.is_visible_in_tree():
		hide_inspection()

func _notification(what: int) -> void:
	if what in [NOTIFICATION_APPLICATION_FOCUS_OUT, NOTIFICATION_APPLICATION_PAUSED]:
		rotating = false
		gesture_button = 0
		build_pressed_ms = -1
		if game != null and is_instance_valid(game.building): game.building.stop_mining()
		if game != null and game.hero != null:
			game.hero.cancel_build_jump()
			game.hero.blocking = false
		if trace_movement and navigating:
			trace_route("application notification %d" % what)
		hold_ground = false
		# Focus loss releases held input. A committed ground path has no
		# dependency on the mouse once its waypoints have been accepted.
		if what == NOTIFICATION_APPLICATION_PAUSED or not desktop or target != null:
			cancel()
		hide_inspection()
