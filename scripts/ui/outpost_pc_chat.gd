extends CanvasLayer
## Compact PC chat + temporary local GM console. The input is intentionally
## invisible on touch devices; keyboard focus blocks movement and hotkeys.
const COMPLETION=preload("res://scripts/debug/gm_completion.gd")
const COMMANDS = preload("res://scripts/debug/gm_commands.gd")
const MAX_LINES: int = 24
const SHOW_SECONDS: float = 12.0
const CHAT_COLOR:=Color.WHITE
const GM_FEEDBACK_COLOR:=Color("#70B5FF")
var game
var root: Control
var frame: PanelContainer
var frame_style: StyleBoxFlat
var heading: Label
var last_chat_size: Vector2 = Vector2.ZERO
var transcript: RichTextLabel
var input: LineEdit
var completion_ghost: Label
var completion_options:=PackedStringArray()
var completion_index:=0
var completion_source: String=""
var completion_authorized:=false
var chat_open: bool = false
var lines: Array[String] = []
var command_feedback: Array[bool] = []
var last_line_time: float = -9999.0

func setup(owner: Node) -> void:
	game = owner

func desktop_available() -> bool:
	return game != null and game.controls != null and bool(game.controls.desktop) and not OS.has_feature("mobile")

func _ready() -> void:
	layer = 30 # Below world map (40), above gameplay HUD.
	name = "OutpostChat"
	root = Control.new()
	root.name = "ChatRoot"
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	frame = PanelContainer.new()
	frame.name = "ChatFrame"
	frame.anchor_top = 1.0
	frame.anchor_bottom = 1.0
	frame.offset_left = 12.0
	frame.offset_right = 420.0
	frame.offset_top = -183.0
	frame.offset_bottom = -28.0
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	frame_style = StyleBoxFlat.new()
	frame_style.bg_color = Color.TRANSPARENT
	frame_style.border_color = Color.TRANSPARENT
	frame_style.set_border_width_all(0)
	frame_style.set_corner_radius_all(0)
	frame_style.set_content_margin_all(6.0)
	frame_style.anti_aliasing = false
	frame.add_theme_stylebox_override("panel", frame_style)
	root.add_child(frame)
	var stack := VBoxContainer.new()
	stack.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stack.add_theme_constant_override("separation", 3)
	frame.add_child(stack)
	heading = Label.new()
	heading.name = "ChatTitle"
	heading.mouse_filter = Control.MOUSE_FILTER_IGNORE
	heading.text = "CHAT    ENTER TO SEND  ·  ESC TO CLOSE"
	heading.add_theme_font_size_override("font_size", 12)
	heading.add_theme_color_override("font_color", CHAT_COLOR)
	heading.add_theme_color_override("font_outline_color", Color("#12141c"))
	heading.add_theme_constant_override("outline_size", 2)
	heading.visible = false
	stack.add_child(heading)
	transcript = RichTextLabel.new()
	transcript.name = "ChatHistory"
	transcript.custom_minimum_size = Vector2(0, 94)
	transcript.size_flags_vertical = Control.SIZE_EXPAND_FILL
	transcript.bbcode_enabled = false # Never evaluate player-provided markup.
	transcript.scroll_following = true
	transcript.mouse_filter = Control.MOUSE_FILTER_IGNORE
	transcript.add_theme_stylebox_override("normal", StyleBoxEmpty.new())
	transcript.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	transcript.add_theme_font_size_override("normal_font_size", 13)
	transcript.add_theme_color_override("default_color", CHAT_COLOR)
	transcript.add_theme_color_override("font_outline_color", Color("#10141c"))
	transcript.add_theme_constant_override("outline_size", 2)
	transcript.add_theme_constant_override("line_separation", 1)
	stack.add_child(transcript)
	input = LineEdit.new()
	input.name = "ChatInput"
	input.placeholder_text = "Message or .help for GM commands" if COMMANDS.enabled() else "Message"
	input.max_length = 180
	input.clear_button_enabled = true
	input.add_theme_font_size_override("font_size", 13)
	input.add_theme_color_override("font_color", CHAT_COLOR)
	input.add_theme_color_override("font_placeholder_color", CHAT_COLOR)
	input.add_theme_color_override("font_outline_color", Color("#10141c"))
	input.add_theme_constant_override("outline_size", 2)
	input.add_theme_color_override("caret_color", CHAT_COLOR)
	var input_style := StyleBoxFlat.new()
	input_style.bg_color = Color.TRANSPARENT
	input_style.border_color = Color.TRANSPARENT
	input_style.set_border_width_all(0)
	input_style.set_corner_radius_all(0)
	input_style.set_content_margin_all(5)
	input.add_theme_stylebox_override("normal", input_style)
	input.add_theme_stylebox_override("focus", input_style)
	input.visible = false
	input.text_submitted.connect(_submit)
	stack.add_child(input)
	completion_ghost=Label.new()
	completion_ghost.name="CommandCompletionGhost"
	completion_ghost.mouse_filter=Control.MOUSE_FILTER_IGNORE
	completion_ghost.clip_text=true
	completion_ghost.vertical_alignment=VERTICAL_ALIGNMENT_CENTER
	completion_ghost.add_theme_font_override("font",input.get_theme_font("font"))
	completion_ghost.add_theme_font_size_override("font_size",input.get_theme_font_size("font_size"))
	completion_ghost.add_theme_color_override("font_color",Color(1,1,1,0.48))
	completion_ghost.add_theme_color_override("font_outline_color",Color(0.06,0.08,0.11,0.7))
	completion_ghost.add_theme_constant_override("outline_size",2)
	input.add_child(completion_ghost)
	completion_ghost.hide()
	input.text_changed.connect(_completion_changed)
	frame.hide()
	_layout_chat()

func _layout_chat() -> void:
	if frame == null:
		return
	var screen: Vector2 = get_viewport().get_visible_rect().size
	if screen.x <= 0.0 or screen.y <= 0.0:
		return
	var left_margin: float = clampf(screen.x * 0.013, 8.0, 16.0)
	var panel_width: float = minf(420.0, maxf(244.0, screen.x * 0.40))
	frame.offset_left = left_margin
	frame.offset_right = left_margin + panel_width
	# Leave the continuous XP bar unobstructed at the bottom of the screen.
	frame.offset_bottom = -maxf(24.0, screen.y * 0.036)
	var panel_height: float = minf(210.0 if chat_open else 157.0, screen.y * (0.48 if chat_open else 0.36))
	frame.offset_top = frame.offset_bottom - panel_height
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	frame_style.bg_color = Color.TRANSPARENT
	frame_style.border_color = Color.TRANSPARENT
	heading.visible = chat_open
	last_chat_size = screen

func _input(event: InputEvent) -> void:
	if not desktop_available() or not event is InputEventKey or not event.pressed or event.echo:
		return
	if chat_open and input.has_focus() and not event.ctrl_pressed and not event.alt_pressed and not event.meta_pressed:
		if event.keycode==KEY_TAB:
			_refresh_completion()
			if event.shift_pressed: _cycle_completion(-1)
			else: _accept_completion()
			get_viewport().set_input_as_handled()
			return
		if event.keycode in [KEY_UP,KEY_DOWN]:
			_refresh_completion()
			if completion_ghost.visible and completion_options.size()>1:
				_cycle_completion(1 if event.keycode==KEY_DOWN else -1)
				get_viewport().set_input_as_handled()
				return
	if event.keycode == KEY_ENTER or event.keycode == KEY_KP_ENTER:
		if chat_open:
			# LineEdit handles submit while it has keyboard focus.
			return
		if game.controls.modal_open():
			return
		open_chat()
		get_viewport().set_input_as_handled()
	elif event.keycode == KEY_ESCAPE and chat_open:
		close_chat()
		get_viewport().set_input_as_handled()

func open_chat() -> void:
	if chat_open or not desktop_available():
		return
	if game.world_map != null and game.world_map.is_open():
		return
	chat_open = true
	frame.show()
	input.show()
	_layout_chat()
	game.hud.move_vector = Vector2.ZERO
	game.hero.stop_interaction_move()
	input.grab_focus()
	_refresh_completion()

func close_chat() -> void:
	chat_open = false
	completion_options.clear()
	completion_source=""
	completion_index=0
	completion_ghost.hide()
	input.clear()
	input.release_focus()
	input.hide()
	_layout_chat()
	last_line_time = Time.get_ticks_msec() / 1000.0
	_refresh_visibility()

func _completion_changed(_value: String) -> void:
	_refresh_completion()

func _refresh_completion() -> void:
	if not is_instance_valid(completion_ghost): return
	var authorized:=COMMANDS.enabled()
	if not chat_open or not input.has_focus() or not authorized or input.has_selection() or input.caret_column!=input.text.length():
		completion_ghost.hide()
		heading.text="CHAT    ENTER TO SEND  ·  ESC TO CLOSE"
		return
	if input.text!=completion_source or authorized!=completion_authorized:
		completion_source=input.text
		completion_authorized=authorized
		completion_options=COMPLETION.suffixes(input.text,game)
		completion_index=0
	_draw_completion()

func _draw_completion() -> void:
	completion_ghost.hide()
	heading.text="CHAT    ENTER TO SEND  ·  ESC TO CLOSE"
	if completion_options.is_empty(): return
	var suffix:=completion_options[completion_index]
	var font:=input.get_theme_font("font")
	var font_size:=input.get_theme_font_size("font_size")
	var left:=input.get_theme_stylebox("normal").get_margin(SIDE_LEFT)
	var x:=left+font.get_string_size(input.text,HORIZONTAL_ALIGNMENT_LEFT,-1,font_size).x
	var available:=input.size.x-x-30.0
	# Long scrolled input: no misleading overlay or covering clear button.
	if available<font.get_string_size(suffix,HORIZONTAL_ALIGNMENT_LEFT,-1,font_size).x: return
	completion_ghost.text=suffix
	completion_ghost.position=Vector2(x+1.0,0.0)
	completion_ghost.size=Vector2(available,input.size.y)
	completion_ghost.show()
	heading.text="TAB COMPLETE  ·  ↑↓ OPTIONS (%d/%d)" % [completion_index+1,completion_options.size()] if completion_options.size()>1 else "TAB COMPLETE  ·  ENTER SEND  ·  ESC CLOSE"

func _cycle_completion(direction: int) -> void:
	if not completion_ghost.visible or completion_options.is_empty(): return
	completion_index=posmod(completion_index+direction,completion_options.size())
	_draw_completion()

func _accept_completion() -> void:
	if not completion_ghost.visible or completion_options.is_empty(): return
	# Only insert the visible suffix; Enter remains the only submit action.
	input.text+=completion_options[completion_index]
	input.caret_column=input.text.length()
	_refresh_completion()

func _submit(message: String) -> void:
	if not chat_open:
		return
	var clean: String = message.strip_edges()
	if clean != "":
		if clean.begins_with("."):
			var result: String = COMMANDS.execute(game, clean)
			if result == "__CHAT_CLEAR__":
				lines.clear()
				command_feedback.clear()
				transcript.clear()
			else:
				add_line("GM", result, COMMANDS.enabled())
		else:
			var display: String = str(game.hud.player_display_name).substr(0, 24)
			add_line(display, clean)
	close_chat()

func add_line(author: String, message: String, is_command_feedback: bool = false) -> void:
	var safe_author: String = author.replace("\n", " ").replace("\r", " ").substr(0, 24)
	var safe_text: String = message.replace("\n", " ").replace("\r", " ").substr(0, 320)
	lines.append("%s: %s" % [safe_author, safe_text])
	command_feedback.append(is_command_feedback)
	while lines.size() > MAX_LINES:
		lines.pop_front()
		command_feedback.pop_front()
	_render_lines()
	last_line_time = Time.get_ticks_msec() / 1000.0
	_refresh_visibility()

func line_color(index: int) -> Color:
	# Command origin, not a player's display name, determines the colour.
	return GM_FEEDBACK_COLOR if index>=0 and index<command_feedback.size() and command_feedback[index] else CHAT_COLOR

func _render_lines() -> void:
	transcript.clear()
	for i in lines.size():
		transcript.push_color(line_color(i))
		transcript.add_text(lines[i] + "\n")
		transcript.pop()

func _refresh_visibility() -> void:
	if frame != null:
		frame.visible = desktop_available() and (chat_open or Time.get_ticks_msec() / 1000.0 - last_line_time < SHOW_SECONDS)

func _process(_delta: float) -> void:
	if get_viewport().get_visible_rect().size != last_chat_size:
		_layout_chat()
	if chat_open: _refresh_completion()
	_refresh_visibility()
