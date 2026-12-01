extends "res://scripts/ui/title_screen.gd"
## Restore the established Adventure menu and loading screen. Native
## terrain is local-only; do not pretend the legacy LAN transport works here.
const NATIVE_LOADING:="res://scenes/ui/native_outpost_loading.tscn"

func _title_updates_allowed()->bool:
	return false

func _has_valid_save()->bool:
	return FileAccess.file_exists("user://voxel_tools_lab/outpost_city_hub_seed64012_v3.sqlite") and DirAccess.dir_exists_absolute("user://voxel_tools_lab/inventory_city_hub_v3")

func _ready()->void:
	super._ready()
	get_tree().quit_on_go_back=false
	if is_instance_valid(_update_button):
		_update_button.disabled=true
	if is_instance_valid(_download_button):
		_download_button.disabled=true
	if is_instance_valid(_update_status):
		_update_status.text="Native 04 • Android GM playtest"
	var version:Label=_canvas.get_node_or_null("Version") as Label
	if version!=null:
		version.text="NATIVE 04\nPLAYTEST"

func _build_adventure_panel()->void:
	super._build_adventure_panel()
	for node in _adventure_panel.find_children("*","Button",true,false):
		var button:Button=node
		if button.text.begins_with("HOST LAN") or button.text.begins_with("JOIN FRIEND"):
			button.disabled=true
			button.tooltip_text="Native voxel multiplayer is not available in this playtest"
	_adventure_ip.editable=false
	_adventure_name.editable=false

func _open_adventure_panel(new_game:bool)->void:
	super._open_adventure_panel(new_game)
	_adventure_heading.text="Resume your native world" if _has_valid_save() else "Begin a new adventure"
	_adventure_feedback.text="Solo playtest • LAN unavailable. Existing native saves are preserved."
	
func _launch_game(_new_adventure:bool,_lan_mode:String="solo",_address:String="",_preferred_name:String="Adventurer")->void:
	if _lan_mode!="solo":
		_adventure_feedback.text="Native multiplayer is not available"
		return
	get_tree().root.set_meta("outpost_native_unified",true)
	get_tree().change_scene_to_file(NATIVE_LOADING)
