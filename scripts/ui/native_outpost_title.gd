extends "res://scripts/ui/title_screen.gd"
## Preserve approved title artwork, settings and layout; native solo launch
## never overwrites or imports the legacy JSON save.
const PORTAL_ART=preload("res://scripts/world/native_portal_art.gd")
const PORTALS = preload("res://scripts/world/native_portal_registry.gd")
const NATIVE_GAME := "res://scenes/outpost_city_voxel_playtest.tscn"

class PortalIcon extends Control:
	var tint:=Color.WHITE
	var grand:=false
	var tier:=0
	func _draw()->void:
		var center:=Vector2(size.x*0.5,size.y*0.54)
		var radius:=Vector2(size.x*(0.26 if grand else 0.21),size.y*(0.37 if grand else 0.31))
		var disk:=PackedVector2Array()
		var outline:=PackedVector2Array()
		for i in range(33):
			var p:=center+Vector2.from_angle(TAU*float(i)/32.0)*radius
			outline.append(p)
			if i<32:
				disk.append(p)
		draw_colored_polygon(disk,Color(tint,0.38))
		draw_polyline(outline,Color("#69523c"),10.0,true)
		draw_polyline(outline,Color("#d6ad60"),5.0,true)
		for i in range(5):
			var a:float=-PI*0.17-PI*0.66*float(i)/4.0
			var p:=center+Vector2(cos(a)*radius.x*1.2,sin(a)*radius.y*1.12)
			draw_colored_polygon(PORTAL_ART.star_points(p,6.0 if i==2 else 4.5),tint if i<=tier else Color("#55515a"))
		for i in range(3):
			draw_rect(Rect2(center.x-radius.x+float(i)*3.0,size.y*0.89+float(i)*3.0,radius.x*2.0-float(i)*6.0,3.0),Color("#aa9070"))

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
		_update_status.text="Native 03 • Android GM playtest" if OS.has_feature("voxel_admin_test") else "Native development build — separate from Alpha releases."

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
		icon.tier=int(destination.tier)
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
	_adventure_heading.text="Visit the protected portal courtyard inside Outpost"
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
