extends SceneTree
const GM=preload("res://scripts/debug/gm_commands.gd")
var failures:=0
func _initialize() -> void:
	call_deferred("_run")
func check(ok: bool,msg: String) -> void:
	if not ok:
		failures+=1
		push_error(msg)
func _run() -> void:
	OS.set_environment("OUTPOST_GM_MODE","1")
	OS.set_environment("OUTPOST_GAMEPLAY_CAMERA","0")
	root.set_meta("outpost_new_adventure",true)
	root.set_meta("outpost_input_mode","desktop")
	var game: Node=(load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(game)
	await process_frame
	check(not game.camera_rotation_locked and not game.camera_zoom_locked,"Developer defaults")
	GM.execute(game,".camera lock")
	check(game.gameplay_camera_budget and game.camera.size==19.0 and game.camera.far==72.0,"Combined lock")
	var angle: float=game.camera_angle_target
	game.drag_camera(40)
	game.rotate_camera(1)
	game.adjust_camera_zoom(9.0)
	check(game.camera_angle_target==angle and game.camera.size==19.0,"Input ignored when locked")
	GM.execute(game,".cam zoom unlock")
	game.adjust_camera_zoom(6.0)
	check(game.camera_rotation_locked and not game.camera_zoom_locked and game.camera.size==25.0 and game.camera.far==120.0,"Independent zoom unlock")
	GM.execute(game,".cam rotation false")
	game.rotate_camera(1)
	check(not game.camera_rotation_locked and game.camera_angle_target!=angle,"Independent yaw unlock")
	GM.execute(game,".cam zoom toggle")
	check(game.camera_zoom_locked and not game.camera_rotation_locked and game.camera.size==19.0,"Zoom toggle")
	check(GM.execute(game,".cam zoom nonsense").begins_with("Usage:") and game.camera_zoom_locked,"Invalid command does not mutate")
	GM.execute(game,".cam unlock")
	check(not game.camera_zoom_locked and not game.camera_rotation_locked,"Combined unlock")
	OS.set_environment("OUTPOST_GM_MODE","0")
	check(GM.execute(game,".cam lock").begins_with("GM mode disabled") and not game.gameplay_camera_budget,"GM authorization")
	OS.set_environment("OUTPOST_GM_MODE","1")
	var chat: Node=game.chat
	chat.add_line("Player","Normal chat")
	chat.add_line("GM","A player with this display name")
	check(chat.line_color(0)==Color.WHITE and chat.line_color(1)==Color.WHITE,"All ordinary chat stays white regardless of name")
	chat.open_chat()
	check(chat.chat_open and chat.input.has_focus() and game.controls.modal_open(),"Chat input focus retained")
	var panel: StyleBoxFlat=chat.frame_style
	var normal: StyleBoxFlat=chat.input.get_theme_stylebox("normal")
	var focused: StyleBoxFlat=chat.input.get_theme_stylebox("focus")
	check(panel.bg_color.a==0 and panel.border_width_left==0 and normal.bg_color.a==0 and focused.bg_color.a==0 and focused.border_width_left==0,"No chat box background or border")
	chat._submit(".cam lock")
	check(not chat.chat_open and game.gameplay_camera_budget and chat.lines.back().contains("locked"),"Real chat submission")
	check(chat.frame.mouse_filter==Control.MOUSE_FILTER_IGNORE and not chat.input.visible,"Closed chat click-through")
	check(chat.line_color(chat.lines.size()-1)==Color("#70B5FF"),"Authorized command feedback is blue")
	check(chat.heading.get_theme_color("font_color")==Color.WHITE and chat.input.get_theme_color("font_color")==Color.WHITE and chat.input.get_theme_color("font_placeholder_color")==Color.WHITE,"Chat heading and input white")
	for i in 26: chat.add_line("Player",str(i))
	check(chat.lines.size()==24 and chat.command_feedback.size()==24 and chat.line_color(0)==Color.WHITE,"History colour metadata evicts with lines")
	chat.open_chat()
	chat._submit(".clear")
	check(chat.lines.is_empty() and chat.command_feedback.is_empty(),"Clear removes colour metadata")
	game.queue_free()
	await process_frame
	print("RENDERER CAMERA CHAT RESULT: %d failures"%failures)
	quit(1 if failures else 0)
