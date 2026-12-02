extends "res://scripts/ui/title_screen.gd"
## Restore the established Adventure menu and loading screen. Native
## terrain is local-only; do not pretend the legacy LAN transport works here.
const BOOT=preload("res://scripts/debug/native_startup_trace.gd")
const BAKED_DATABASE=preload("res://scripts/debug/native_baked_probe.gd")
var _launch_in_progress:=false
var startup_report:=""
const NATIVE_LOADING:="res://scenes/ui/native_outpost_loading.tscn"
const CLASSIC_LOADING:="res://scenes/ui/world_loading.tscn"
const CLASSIC_SAVE:="user://outpost_restored_archipelago_progress_v1.json"
var _classic_entry:Button

func _title_updates_allowed()->bool:
	return false

func _has_valid_save()->bool:
	return _has_expanded_save()

func _has_expanded_save()->bool:
	return not preload("res://scripts/world/continental_progress.gd").load_progress(CLASSIC_SAVE,false).is_empty()

func _has_classic_save_files()->bool:
	return FileAccess.file_exists(CLASSIC_SAVE) or FileAccess.file_exists(CLASSIC_SAVE+".bak")

func _has_native_save()->bool:
	return BAKED_DATABASE.has_database_header("user://voxel_tools_lab/outpost_city_baked_probe_seed64012_v1.sqlite") and DirAccess.dir_exists_absolute("user://voxel_tools_lab/inventory_city_baked_probe_v1")

func _ready()->void:
	super._ready()
	get_tree().quit_on_go_back=false
	if is_instance_valid(_update_button):
		_update_button.disabled=true
	if is_instance_valid(_download_button):
		_download_button.disabled=true
	if is_instance_valid(_update_status):
		_update_status.text="Outpost • restoration playtest"
	var version:Label=_canvas.get_node_or_null("Version") as Label
	if version!=null:
		version.text="OUTPOST"
	startup_report=BOOT.previous()
	if not startup_report.is_empty():
		var report_button:=_menu_button("COPY LAST STARTUP REPORT",_copy_startup_report)
		report_button.position=Vector2(18,660)
		report_button.size=Vector2(275,44)
		report_button.custom_minimum_size=Vector2(275,44)
		report_button.add_theme_font_size_override("font_size",13)
		_canvas.add_child(report_button)
	if OS.has_feature("voxel_emulator_probe") or OS.has_feature("voxel_classic_emulator_probe"):
		await get_tree().create_timer(2.0).timeout
		if is_inside_tree():
			_open_adventure_panel(false)
			await get_tree().create_timer(1.0).timeout
			if is_inside_tree():
				if OS.has_feature("voxel_classic_emulator_probe"): _launch_classic()
				else: _launch_game(false)

func _build_adventure_panel()->void:
	super._build_adventure_panel()
	var stack:=_adventure_heading.get_parent() as VBoxContainer
	_classic_entry=_menu_button("PLAY OUTPOST",_launch_classic)
	stack.add_child(_classic_entry)
	stack.move_child(_classic_entry,1)
	for node in _adventure_panel.find_children("*","Button",true,false):
		var button:Button=node
		if button.text.begins_with("SOLO"):
			button.text="NATIVE TERRAIN DIAGNOSTIC"
			button.visible=OS.has_feature("voxel_emulator_probe")
		if button.text.begins_with("HOST LAN") or button.text.begins_with("JOIN FRIEND"):
			button.disabled=true
			button.tooltip_text="Multiplayer is not available in this restoration playtest"
			button.hide()
	_adventure_ip.editable=false
	_adventure_name.editable=false
	_adventure_ip.get_parent().hide()
	for node in stack.get_children():
		if node is Label and node.text.begins_with("JOIN A FRIEND"):
			node.hide()

func _open_adventure_panel(new_game:bool)->void:
	super._open_adventure_panel(new_game)
	_adventure_heading.text="Your Outpost adventure"
	_classic_entry.text="CONTINUE OUTPOST" if _has_expanded_save() else "PLAY OUTPOST"
	_adventure_feedback.text="Explore Outpost, its islands and the expanded voxel wilderness."
	
func _on_play()->void:
	# Play goes straight through the original world loading screen.
	_launch_classic()

func _begin_continue()->void:
	if _has_expanded_save(): _launch_classic()
	else: _open_adventure_panel(false)

func _launch_classic()->void:
	if _launch_in_progress or not is_inside_tree():
		return
	# An unreadable checkpoint is not a new adventure. Preserve it for
	# recovery and avoid showing an apparently fresh, unsavable game.
	var continuing:bool=_has_classic_save_files()
	if continuing and not _has_expanded_save():
		_adventure_feedback.text="Outpost save could not be read. Your existing files are preserved."
		return
	_launch_in_progress=true
	var tree:=get_tree()
	# Entering the adventure never overwrites a prior save.
	tree.root.set_meta("outpost_new_adventure",not continuing)
	tree.root.set_meta("outpost_lan_mode","solo")
	tree.root.set_meta("outpost_classic_restoration",true)
	var result:=tree.change_scene_to_file(CLASSIC_LOADING)
	if result!=OK:
		for key in ["outpost_new_adventure","outpost_lan_mode","outpost_classic_restoration"]:
			tree.root.remove_meta(key)
		_launch_in_progress=false
		_adventure_feedback.text="Could not open classic world: "+error_string(result)

func _launch_game(_new_adventure:bool,_lan_mode:String="solo",_address:String="",_preferred_name:String="Adventurer")->void:
	if _lan_mode!="solo":
		_adventure_feedback.text="Multiplayer is not available in this restoration playtest"
		return
	# The exported RPG has one adventure entry. Only the dedicated
	# developer emulator fixture may enter the standalone native lab.
	if not OS.has_feature("voxel_emulator_probe"):
		_launch_classic()
		return
	if _launch_in_progress or not is_inside_tree(): return
	_launch_in_progress=true
	var tree:=get_tree()
	tree.root.set_meta("outpost_native_unified",true)
	var result:=tree.change_scene_to_file(NATIVE_LOADING)
	if result!=OK:
		tree.root.remove_meta("outpost_native_unified")
		_launch_in_progress=false
		_adventure_feedback.text="Could not open native diagnostic: "+error_string(result)

func _copy_startup_report()->void:
	DisplayServer.clipboard_set(startup_report)
	if is_instance_valid(_update_status):
		_update_status.text="Startup report copied — paste it into ChatGPT"
