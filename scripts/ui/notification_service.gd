extends CanvasLayer
## One bounded, non-interactive presentation channel for local player feedback.
## World positions are projected into logical viewport pixels every frame.
const MAX_ACTIVE := 3
const MAX_COMBAT := 12
const SERVICE_GROUP := "outpost_notification_service"
const DURATION := 1.8
const RISE := 56.0
const PRIORITY_RECEIPT := 0
const PRIORITY_INFO := 1
const PRIORITY_WARNING := 2
const PRIORITY_ERROR := 3
const WARNING_DURATION := 2.2
const REFRESH_MIN_AGE := 0.35
const ERROR_COLOR := Color("#ff7777")
const WARNING_COLOR := Color("#efbd69")
const INFO_COLOR := Color("#f3e8d2")
const LOOT_COLOR := Color("#f6e3ab")
const XP_COLOR := Color("#c6a1ff")
const HEAL_COLOR := Color("#7ce29a")
var game: Node
var overlay: Control
var pool: Array[Label] = []
var active: Array[Dictionary] = []
var combat_pool: Array[Label3D] = []
var combat_active: Array[Dictionary] = []
var _layout_size := Vector2.ZERO

func setup(ref: Node) -> void:
	game = ref

func _ready() -> void:
	# Above the inventory canvas (layer 8), but never captures input.
	layer = 9
	overlay = Control.new()
	overlay.name = "FloatingFeedback"
	overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(overlay)
	overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for i in range(MAX_ACTIVE):
		var label := Label.new()
		label.name = "Feedback%d" % i
		label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		label.add_theme_font_size_override("font_size", 18)
		label.add_theme_color_override("font_outline_color", Color("#20201f"))
		label.add_theme_constant_override("outline_size", 5)
		label.hide()
		overlay.add_child(label)
		pool.append(label)
	# Separate depth-tested pool: combat cannot evict local action messages.
	add_to_group(SERVICE_GROUP)
	for i in range(MAX_COMBAT):
		var number := Label3D.new()
		number.name = "PooledDamageNumber%d" % i
		number.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		number.no_depth_test = false
		number.font_size = 54
		number.pixel_size = 0.006
		number.outline_modulate = Color("241a24")
		number.outline_size = 12
		number.hide()
		add_child(number)
		combat_pool.append(number)
	set_process(false)

static func is_announcement(message: String) -> bool:
	var lower := message.to_lower()
	return lower.begins_with("welcome to outpost") or lower.begins_with("level up!") or lower.begins_with("defeated!") or lower.begins_with("party dungeon cleared") or lower.begins_with("quest completed") or lower.begins_with("server restart") or lower.begins_with("weapon mastery!")

static func legacy_color(message: String) -> Color:
	var lower := message.to_lower()
	for prefix in ["cannot", "can't", "unable", "invalid", "blocked", "no safe", "too far", "out of range", "not enough", "you cannot", "placement failed"]:
		if lower.begins_with(prefix):
			return ERROR_COLOR
	for prefix in ["no ", "need ", "bag full", "inventory full", "overloaded", "craft cancelled", "enchant cancelled", "make more room", "craft a", "hold and drag", "cooldown"]:
		if lower.begins_with(prefix):
			return WARNING_COLOR
	if lower.begins_with("used ") and lower.contains("health"):
		return HEAL_COLOR
	return INFO_COLOR

func feedback(message: String) -> void:
	var tint := legacy_color(message)
	var priority := PRIORITY_ERROR if tint == ERROR_COLOR else PRIORITY_WARNING if tint == WARNING_COLOR else PRIORITY_INFO
	_show("message:" + message, message, tint, 0, priority)

func error(message: String) -> void:
	_show("message:" + message, message, ERROR_COLOR, 0, PRIORITY_ERROR)

func warning(message: String) -> void:
	_show("message:" + message, message, WARNING_COLOR, 0, PRIORITY_WARNING)

func loot(item_id: String, amount: int) -> void:
	if amount <= 0 or item_id.is_empty():
		return
	_show("loot:" + item_id, item_id.replace("_", " ").capitalize(), LOOT_COLOR, amount, PRIORITY_RECEIPT)

func experience(amount: int) -> void:
	if amount > 0:
		_show("xp", "XP", XP_COLOR, amount, PRIORITY_RECEIPT)

func healing(amount: int) -> void:
	if amount > 0:
		_show("heal", "HP", HEAL_COLOR, amount, PRIORITY_INFO)

## Preserve impact coordinates even if an actor dies or moves.
func damage_at(parent: Node3D, at: Vector3, damage: int, tint: Color, lethal: bool = false) -> bool:
	if damage <= 0 or not is_instance_valid(game) or not is_instance_valid(parent):
		return false
	if parent != game and not game.is_ancestor_of(parent):
		return false
	if combat_pool.is_empty():
		return false
	var number: Label3D
	if combat_active.size() >= MAX_COMBAT:
		var oldest: Dictionary = combat_active.pop_front()
		number = oldest["label"]
	else:
		for candidate in combat_pool:
			if not candidate.visible:
				number = candidate
				break
	if number == null:
		return false
	var lane := 0
	for entry in combat_active:
		var impact: Vector3 = entry["impact"]
		if impact.distance_to(at) < 0.7:
			lane += 1
	var origin := at + Vector3.UP * (0.8 + minf(float(lane), 3.0) * 0.22)
	number.global_position = origin
	number.text = "-%d" % damage
	number.modulate = tint
	number.show()
	combat_active.append({"label": number, "impact": at, "origin": origin, "age": 0.0, "duration": 0.9 if lethal else 0.72, "tint": tint})
	set_process(true)
	return true

func _advance_combat(delta: float) -> void:
	for i in range(combat_active.size() - 1, -1, -1):
		var entry: Dictionary = combat_active[i]
		var number: Label3D = entry["label"]
		var age: float = float(entry["age"]) + delta
		var duration: float = entry["duration"]
		if age >= duration:
			number.hide()
			combat_active.remove_at(i)
			continue
		entry["age"] = age
		var origin: Vector3 = entry["origin"]
		number.global_position = origin + Vector3.UP * age * 1.15
		var tint: Color = entry["tint"]
		tint.a = minf(1.0, (duration - age) * 3.2)
		number.modulate = tint

func _show(key: String, message: String, tint: Color, amount: int = 0, priority: int = PRIORITY_INFO) -> void:
	if overlay == null or message.strip_edges().is_empty():
		return
	for i in range(active.size()):
		var entry: Dictionary = active[i]
		if entry["key"] == key:
			entry["amount"] = int(entry["amount"]) + amount
			# Refresh the lifetime, never rewind the rise animation.
			if float(entry["age"]) >= REFRESH_MIN_AGE:
				entry["age"] = 0.15
			if priority >= int(entry["priority"]):
				entry["priority"] = priority
				_update_text(entry, message, tint)
			_render()
			return
	if active.size() >= MAX_ACTIVE:
		# Drop a low-priority receipt before displacing an actionable failure.
		# Equal priorities replace the oldest slot; lower priorities are ignored.
		var victim := 0
		for i in range(1, active.size()):
			if int(active[i]["priority"]) < int(active[victim]["priority"]):
				victim = i
		if priority < int(active[victim]["priority"]):
			return
		var evicted: Dictionary = active[victim]
		var old_label: Label = evicted["label"]
		old_label.hide()
		active.remove_at(victim)
	var free_label: Label
	for candidate in pool:
		var used := false
		for entry in active:
			if entry["label"] == candidate:
				used = true
				break
		if not used:
			free_label = candidate
			break
	if free_label == null:
		return
	var new_entry := {"key": key, "label": free_label, "amount": amount, "age": 0.0, "motion_age": 0.0, "priority": priority}
	active.append(new_entry)
	_update_text(new_entry, message, tint)
	set_process(true)
	_render()

static func lifetime(priority: int) -> float:
	return WARNING_DURATION if priority >= PRIORITY_WARNING else DURATION

func _update_text(entry: Dictionary, message: String, tint: Color) -> void:
	var label: Label = entry["label"]
	var amount: int = int(entry["amount"])
	label.text = "+%d %s" % [amount, message] if amount > 0 else message
	label.add_theme_color_override("font_color", tint)

func _process(delta: float) -> void:
	_advance_combat(delta)
	for i in range(active.size() - 1, -1, -1):
		var entry: Dictionary = active[i]
		entry["age"] = float(entry["age"]) + delta
		entry["motion_age"] = minf(DURATION, float(entry["motion_age"]) + delta)
		if float(entry["age"]) >= lifetime(int(entry["priority"])):
			var label: Label = entry["label"]
			label.hide()
			active.remove_at(i)
	if active.is_empty():
		if combat_active.is_empty():
			set_process(false)
		return
	_render()

func _render() -> void:
	var screen := get_viewport().get_visible_rect().size
	if screen.x <= 0.0 or screen.y <= 0.0:
		return
	var anchor := Vector2(screen.x * 0.5, screen.y * 0.25)
	var camera := get_viewport().get_camera_3d()
	var modal := false
	if is_instance_valid(game):
		var controls: Variant = game.get("controls")
		modal = is_instance_valid(controls) and controls.has_method("modal_open") and controls.modal_open()
		var hero: Variant = game.get("hero")
		if not modal and is_instance_valid(hero) and hero is Node3D and is_instance_valid(camera):
			var world: Vector3 = hero.global_position + Vector3.UP * 2.45
			if not camera.is_position_behind(world):
				anchor = camera.unproject_position(world)
	# Keep text readable at viewport edges and during menu interactions.
	var ui_scale := clampf(minf(screen.x / 1280.0, screen.y / 720.0), 0.8, 1.5)
	var width := maxf(1.0, minf(420.0 * ui_scale, screen.x - 20.0))
	# Highest priority takes the position nearest the player, especially at
	# the upper screen edge; newer messages win equal-priority ties.
	var next_bottom := screen.y - 8.0
	for priority in range(PRIORITY_ERROR, PRIORITY_RECEIPT - 1, -1):
		for i in range(active.size() - 1, -1, -1):
			var entry: Dictionary = active[i]
			if int(entry["priority"]) != priority:
				continue
			var label: Label = entry["label"]
			var age: float = float(entry["age"])
			if not screen.is_equal_approx(_layout_size) or not is_equal_approx(label.size.x, width):
				label.add_theme_font_size_override("font_size", roundi(18.0 * ui_scale))
				label.size.x = width
			var height := maxf(label.get_minimum_size().y, 26.0 * ui_scale)
			label.size.y = height
			var motion: float = float(entry["motion_age"]) / DURATION
			var lift := RISE * ui_scale * (1.0 - pow(1.0 - motion, 2.0))
			var fade_in := clampf(float(entry["motion_age"]) / 0.15, 0.0, 1.0)
			var fade_out := clampf((lifetime(priority) - age) / 0.75, 0.0, 1.0)
			label.modulate.a = fade_in * fade_out
			var y := minf(anchor.y - height - lift, next_bottom - height)
			label.position = Vector2(clampf(anchor.x - width * 0.5, 10.0, maxf(10.0, screen.x - width - 10.0)), clampf(y, 8.0, maxf(8.0, screen.y - height - 8.0)))
			# If the entire stack cannot fit above the avatar, suppress older entries
			# rather than drawing overlapping text at the upper screen edge.
			label.visible = next_bottom >= height + 8.0
			if label.visible:
				next_bottom = label.position.y - 4.0 * ui_scale
	_layout_size = screen
