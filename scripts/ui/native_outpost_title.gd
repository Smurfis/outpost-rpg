extends "res://scripts/ui/title_screen.gd"
## Preserve approved title artwork, settings and layout; native solo launch
## never overwrites or imports the legacy JSON save.
const PORTALS = preload("res://scripts/world/native_portal_registry.gd")
const NATIVE_GAME := "res://scenes/outpost_city_voxel_playtest.tscn"

class PortalIcon extends Control:
	var tint:=Color.WHITE
	var grand:=false
	func _draw()->void:
		var w:=size.x
		var h:=size.y
		var half:=w*0.35 if grand else w*0.25
		var left:=w*0.5-half
		var right:=w*0.5+half
		var top:=h*0.08 if grand else h*0.22
		var bottom:=h*0.87
		draw_rect(Rect2(left+9,top+9,half*2-18,bottom-top-9),Color(tint,0.42))
		draw_rect(Rect2(left,top,9,bottom-top),Color("#929086"))
		draw_rect(Rect2(right-9,top,9,bottom-top),Color("#929086"))
		draw_rect(Rect2(left,top,half*2,10),Color("#b8a174"))
		draw_rect(Rect2(left-6,bottom,half*2+12,8),Color("#756a59"))
		if grand:
			draw_rect(Rect2(left-5,top-5,half*2+10,6),Color("#c5a66c"))

func _title_updates_allowed()->bool:
	return false

func _has_valid_save()->bool:
	return FileAccess.file_exists("user://voxel_tools_lab/outpost_city_hub_seed64012_v3.sqlite") and DirAccess.dir_exists_absolute("user://voxel_tools_lab/inventory_city_hub_v3")

func _ready()->void:
	super._ready()
	if is_instance_valid(_update_button):
		_update_button.disabled=true
	if is_instance_valid(_download_button):
		_download_button.disabled=true
	if is_instance_valid(_update_status):
		_update_status.text="Native development build — mining, building and flowing water. Separate from Alpha."

func _build_adventure_panel()->void:
	_adventure_dim=ColorRect.new()
	_adventure_dim.name="AdventureShade"
	_adventure_dim.color=Color(0.03,0.02,0.05,0.65)
	_adventure_dim.size=DESIGN
	_adventure_dim.mouse_filter=Control.MOUSE_FILTER_STOP
	_canvas.add_child(_adventure_dim)
	var parts:=_menu_frame("EXPEDITIONS  •  OUTPOST",1040.0,484.0)
	_adventure_panel=parts.frame
	_adventure_panel.name="AdventurePanel"
	var stack:VBoxContainer=parts.stack
	_adventure_heading=_menu_label("Choose a destination to inspect",20)
	stack.add_child(_adventure_heading)
	var row:=HBoxContainer.new()
	row.add_theme_constant_override("separation",10)
	stack.add_child(row)
	for destination:Dictionary in PORTALS.DESTINATIONS:
		var column:=VBoxContainer.new()
		column.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		row.add_child(column)
		var icon:=PortalIcon.new()
		icon.tint=PORTALS.tint(int(destination.tier))
		icon.grand=destination.get("class")=="grand"
		icon.custom_minimum_size=Vector2(120,108)
		icon.mouse_filter=Control.MOUSE_FILTER_IGNORE
		column.add_child(icon)
		var stars:=Label.new()
		stars.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
		stars.text=PORTALS.stars(int(destination.tier))
		stars.add_theme_color_override("font_color",icon.tint)
		stars.add_theme_font_size_override("font_size",24)
		column.add_child(stars)
		var button:=Button.new()
		button.text=String(destination.title)+"\n"+("Available" if PORTALS.available(destination,true) else "Locked")
		button.custom_minimum_size=Vector2(164,64)
		button.add_theme_font_size_override("font_size",17)
		column.add_child(button)
		button.pressed.connect(_inspect_portal.bind(String(destination.id)))
	_adventure_feedback=_menu_label("Choose an expedition to see its destination.",18)
	_adventure_feedback.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	_adventure_feedback.custom_minimum_size.y=48
	stack.add_child(_adventure_feedback)
	stack.add_child(_menu_button("ENTER OUTPOST  •  SOLO",func()->void:_launch_game(false)))
	stack.add_child(_menu_button("BACK",_close_adventure_panel))
	_adventure_panel.hide()
	_adventure_dim.hide()

func _open_adventure_panel(_new_game:bool)->void:
	super._open_adventure_panel(false)
	_adventure_heading.text="Explore, mine, build and experiment with water in Outpost"
	_inspect_portal("goblin_approach")

func _inspect_portal(id:String)->void:
	var row:=PORTALS.by_id(id)
	if row.is_empty():
		return
	_adventure_feedback.text=String(row.description)+(" Enter Outpost to travel there." if PORTALS.available(row,true) else " This destination is not open yet.")
	_adventure_feedback.add_theme_color_override("font_color",PORTALS.tint(int(row.tier)))

func _launch_game(_new_adventure:bool,_lan_mode:String="solo",_address:String="",_preferred_name:String="Adventurer")->void:
	get_tree().root.set_meta("outpost_native_unified",true)
	get_tree().change_scene_to_file(NATIVE_GAME)
