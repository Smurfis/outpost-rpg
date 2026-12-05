extends Control
## Circular frame around the same live 3D camera used by the full world map.
const RIM: Color = Color("cba668")
const DARK_WOOD: Color = Color("382719")
const INNER_WOOD: Color = Color("765033")
var game: Node

func setup(game_ref: Node) -> void:
	game = game_ref

func _ready() -> void:
	name = "LiveWorldMinimap"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR

func _process(_delta: float) -> void:
	if game == null or not is_instance_valid(game):
		return
	var manager: Node = game.get_node_or_null("Dungeons")
	var in_dungeon: bool = manager != null and manager.get("active_instance") != null
	visible = not in_dungeon
	if visible:
		queue_redraw()

static func terrain_colour(zone: String) -> Color:
	match zone:
		"water": return Color("28677b")
		"wet_sand": return Color("aba282")
		"dry_sand": return Color("ddc696")
		"grass_sand": return Color("91a96a")
		"coastal_soil": return Color("78975c")
		_: return Color("719a51")

func _draw() -> void:
	if game == null:
		return
	var radius: float = minf(size.x, size.y) * 0.5 - 7.0
	if radius <= 5.0:
		return
	var center: Vector2 = size * 0.5
	var interior: float = radius - 4.3
	draw_circle(center + Vector2(0, 1), radius + 4.0, Color("1e1712"))
	draw_circle(center, radius + 2.0, DARK_WOOD)
	draw_circle(center, radius, INNER_WOOD)
	draw_circle(center, radius - 2.0, RIM)
	draw_circle(center, interior, Color("182c2b"))
	var world_map = game.get("world_map")
	if world_map != null and world_map.map_viewport != null:
		var points := PackedVector2Array()
		var uvs := PackedVector2Array()
		for index in range(96):
			var direction := Vector2.from_angle(float(index) * TAU / 96.0)
			points.append(center + direction * interior)
			uvs.append(Vector2(0.5, 0.5) + direction * 0.5)
		draw_polygon(points, PackedColorArray([Color.WHITE]), uvs, world_map.map_viewport.get_texture())
	for index in range(8):
		var a: float = float(index) * TAU / 8.0 - PI * 0.5
		var direction := Vector2(cos(a), sin(a))
		draw_line(center + direction * (radius - (5.0 if index % 2 == 0 else 2.0)), center + direction * (radius + 2.0), Color("f2d599") if index % 2 == 0 else Color("a8804b"), 2.0)
	draw_arc(center, radius - 4.0, 0.0, TAU, 72, Color("d8ad68", 0.80), 1.4, true)
	# The map camera follows gameplay yaw, so north travels with the scenery.
	var angle: float = float(game.get("camera_angle"))
	var north := Vector2(sin(angle), -cos(angle))
	draw_string(ThemeDB.fallback_font, center + north * (radius - 13.0) + Vector2(-5, 5), "N", HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color("fff3cc"))
