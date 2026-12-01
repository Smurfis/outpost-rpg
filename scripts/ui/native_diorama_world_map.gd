extends Control
## Full-screen map of known native floor geometry. Gameplay world is not
## moved, clipped, rendered twice or queried for undiscovered geometry.
const MODEL = preload("res://scripts/world/voxel_diorama_map.gd")
const EXPLORE = preload("res://scripts/world/voxel_exploration_map.gd")
const CATALOG = preload("res://scripts/world/voxel_block_catalog.gd")
const GOLD := Color("#e4cb98")
var game
var known := {}
var local := {}
var floors: Array[int] = []
var floor_index := 0
var overview := false
var focus := Vector3.ZERO
var yaw := 0
var zoom := 9.0
var pan := Vector2.ZERO
var dragging := false
var current_seed: Variant = null
var tunnel := {}
var tunnel_label: Label
var geometry: Array[Dictionary] = []
var floor_label: Label
var overview_button: Button
var up_button: Button
var down_button: Button
var admin_editor:Node3D
var admin_toggle:Button
var admin_panel:PanelContainer
var admin_status:Label
var admin_feedback:Label
var admin_fly:Button
var admin_noclip:Button
var admin_return:Button
var admin_land:Button
var admin_cancel:Button

func setup(world) -> void:
	game=world
	mouse_filter=Control.MOUSE_FILTER_STOP
	clip_contents=true
	hide()

func _ready() -> void:
	var header:=HBoxContainer.new()
	add_child(header)
	header.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	header.offset_left=24
	header.offset_right=-24
	header.offset_top=18
	header.offset_bottom=58
	header.add_theme_constant_override("separation",12)
	var title:=Label.new()
	title.text="OUTPOST  /  EXPLORATION"
	title.add_theme_font_size_override("font_size",22)
	title.add_theme_color_override("font_color",GOLD)
	header.add_child(title)
	tunnel_label=Label.new()
	tunnel_label.add_theme_color_override("font_color",Color("#9ec7d2"))
	header.add_child(tunnel_label)
	var space:=Control.new()
	space.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	header.add_child(space)
	if game.touch_enabled:
		_button(header,"−",func():_zoom_by(1.0/1.2))
		_button(header,"+",func():_zoom_by(1.2))
	var close:=Button.new()
	close.text="Close  [M]"
	close.focus_mode=Control.FOCUS_NONE
	close.pressed.connect(close_map)
	header.add_child(close)
	var bar:=HBoxContainer.new()
	add_child(bar)
	bar.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	bar.offset_left=-315
	bar.offset_right=315
	bar.offset_top=-72
	bar.offset_bottom=-20
	bar.alignment=BoxContainer.ALIGNMENT_CENTER
	bar.add_theme_constant_override("separation",8)
	up_button=_button(bar,"▲ Higher",func():step_floor(-1))
	floor_label=Label.new()
	floor_label.custom_minimum_size.x=115
	floor_label.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	floor_label.add_theme_color_override("font_color",GOLD)
	bar.add_child(floor_label)
	down_button=_button(bar,"▼ Lower",func():step_floor(1))
	overview_button=_button(bar,"Overview",toggle_overview)
	_button(bar,"Rotate",rotate_map)
	_button(bar,"Center",recenter)
	_button(bar,"Fit tunnel",_fit_tunnel)
	resized.connect(queue_redraw)

func _button(parent: Control,label: String,action: Callable) -> Button:
	var button:=Button.new()
	button.text=label
	button.focus_mode=Control.FOCUS_NONE
	button.pressed.connect(action)
	parent.add_child(button)
	return button

func open_map() -> void:
	if not is_instance_valid(game) or not is_instance_valid(game.player):
		return
	known=MODEL.snapshot(game.ledger.rpg_explored,game.map_changes)
	current_seed=null
	tunnel.clear()
	overview=false
	zoom=9.0
	recenter()
	show()

func close_map() -> void:
	if is_instance_valid(admin_panel):
		admin_panel.hide()
	dragging=false
	hide()

func recenter() -> void:
	var at: Vector3=game.player.global_position
	focus=Vector3(at.x,floorf(at.y-0.825),at.z)
	current_seed=MODEL.current_tunnel(known,Vector3i(focus.floor()),game.map_is_underground(Vector3i(focus.floor())))
	_refresh_tunnel()
	pan=Vector2.ZERO
	_rebuild_region(int(focus.y))
	if not tunnel.is_empty():
		_fit_tunnel()

func _rebuild_region(preferred_y: int) -> void:
	local=MODEL.local_tiles(known,Vector2(focus.x,focus.z))
	var elevations:=local.duplicate()
	elevations.merge(tunnel,true)
	floors=MODEL.levels(elevations)
	floor_index=0
	var distance:=999999
	for i in range(floors.size()):
		var d:=absi(floors[i]-preferred_y)
		if d<distance:
			distance=d
			floor_index=i
	_rebuild_geometry()

func step_floor(direction: int) -> void:
	if floors.is_empty():
		return
	if overview:
		zoom=9.0
		pan=Vector2.ZERO
	overview=false
	floor_index=clampi(floor_index+direction,0,floors.size()-1)
	# Clip surrounding terrain without translating the camera or tunnel.
	_rebuild_geometry()

func toggle_overview() -> void:
	overview=not overview
	if not overview:
		zoom=9.0
		pan=Vector2.ZERO
	_rebuild_geometry()
	if overview:
		_fit_overview()

func rotate_map() -> void:
	yaw=posmod(yaw+1,4)
	_rebuild_geometry()
	if overview:
		_fit_overview()

func _rebuild_geometry() -> void:
	geometry.clear()
	var ceiling: int=floors[floor_index] if not floors.is_empty() else int(focus.y)
	var selected:=MODEL.xray_tiles(local,tunnel,ceiling,overview)
	for cell in selected:
		var value: int=selected[cell]
		var corners:=MODEL.surface_corners(cell,value)
		var tint:=CATALOG.tint(value%EXPLORE.UNDERGROUND)
		var underground:=MODEL.is_underground(value)
		var focused:=tunnel.has(cell)
		if underground:
			tint=Color("#c4d4d2") if focused else Color("#66818e")
			if focused and cell.y<ceiling:
				tint=Color("#86c7da")
			elif focused and cell.y>ceiling:
				tint=Color("#b6c2bd")
		elif not tunnel.is_empty():
			tint=tint.darkened(0.48)
		# Draw surrounding terrain first, dim other caves, then the
		# selected connected tunnel as an unobstructed X-ray overlay.
		var group:=2 if focused else 1 if underground else 0
		geometry.append({"cell":cell,"corners":corners,"tint":tint,"group":group,"key":MODEL.depth_key(Vector3(cell)+Vector3(0.5,0.5,0.5),yaw)})
	geometry.sort_custom(func(a:Dictionary,b:Dictionary)->bool:
		return a.group<b.group if a.group!=b.group else a.key<b.key)
	if is_instance_valid(tunnel_label):
		tunnel_label.text="Current cave · %d explored tiles"%tunnel.size() if not tunnel.is_empty() else "Exploration map"
	if is_instance_valid(floor_label):
		floor_label.text="Y %d%s" % [ceiling," · ALL" if overview else ""]
		up_button.disabled=floors.is_empty() or floor_index==0
		down_button.disabled=floors.is_empty() or floor_index>=floors.size()-1
		overview_button.text="Cutaway" if overview else "Overview"
	queue_redraw()

func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		if event.pressed and event.button_index in [MOUSE_BUTTON_WHEEL_UP,MOUSE_BUTTON_WHEEL_DOWN]:
			var direction: int=-1 if event.button_index==MOUSE_BUTTON_WHEEL_UP else 1
			if event.ctrl_pressed:
				zoom=clampf(zoom*pow(1.15,-direction),3.0,24.0)
				queue_redraw()
			else:
				step_floor(direction)
			accept_event()
		elif event.button_index==MOUSE_BUTTON_LEFT:
			dragging=event.pressed
			accept_event()
	elif event is InputEventMouseMotion and dragging:
		pan+=event.relative
		# Rebase the region only after dragging a substantial distance.
		# Invert the horizontal isometric projection at the selected Y.
		if pan.length()>zoom*30.0:
			var offset:=Vector2(pan.x/(zoom*0.8660254),pan.y/(zoom*0.5))
			var xz:=Vector2((offset.x+offset.y)*0.5,(offset.y-offset.x)*0.5).rotated(-float(yaw)*PI*0.5)
			focus.x-=xz.x
			focus.z-=xz.y
			pan=Vector2.ZERO
			var ceiling: int=floors[floor_index] if not floors.is_empty() else int(focus.y)
			_rebuild_region(ceiling)
		queue_redraw()
		accept_event()

func _screen(point: Vector3) -> Vector2:
	return size*0.5+pan+MODEL.project(point,focus,yaw,zoom)

func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO,size),Color("#151a20fa"))
	var font:=ThemeDB.fallback_font
	var hint: String="Higher / Lower: clip terrain  •  + / −: zoom  •  Drag: pan" if game.touch_enabled else "Scroll: clip terrain  •  Ctrl + scroll: zoom  •  Drag: pan"
	draw_string(font,Vector2(24,84),hint,HORIZONTAL_ALIGNMENT_LEFT,-1,15,GOLD)
	draw_string(font,Vector2(24,108),"Bright: current cave  •  Dim: other explored caves  •  Darkness: unexplored",HORIZONTAL_ALIGNMENT_LEFT,-1,13,Color("#a9b8bc"))
	if geometry.is_empty():
		draw_string(font,size*0.5-Vector2(110,0),"Explore to reveal your map",HORIZONTAL_ALIGNMENT_LEFT,-1,17,GOLD)
		return
	for tile in geometry:
		var corners: PackedVector3Array=tile.corners
		var points:=PackedVector2Array()
		for corner in corners:
			points.append(_screen(corner))
		var tint: Color=tile.tint
		# Show shallow vertical cut faces and the actual slope top.
		for i in range(4):
			var j:=posmod(i+1,4)
			var a:=points[i]
			var b:=points[j]
			if (b-a).x<=0:
				continue
			var down:=Vector2(0,zoom*0.35)
			draw_colored_polygon(PackedVector2Array([a,b,b+down,a+down]),tint.darkened(0.32))
		draw_colored_polygon(points,tint)
		for i in range(4):
			draw_line(points[i],points[posmod(i+1,4)],tint.darkened(0.12),1.0)
	if not is_instance_valid(game):
		return
	var at: Vector3=game.player.global_position
	var player_cell:=Vector3i((at-Vector3.UP*0.825).floor())
	if overview or tunnel.has(player_cell) or (not floors.is_empty() and player_cell.y<=floors[floor_index]) or MODEL.is_underground(int(known.get(player_cell,0))):
		var p:=_screen(at-Vector3.UP*0.7)
		draw_circle(p,7.0,Color("#382719"))
		draw_circle(p,4.5,GOLD)
		draw_string(font,p+Vector2(10,-5),"YOU",HORIZONTAL_ALIGNMENT_LEFT,-1,12,GOLD)
	for id in game.ledger.rpg_graves:
		var pos: Vector3=game.ledger.rpg_graves[id].position
		var cell:=Vector3i((pos-Vector3.UP*0.825).floor())
		if not tunnel.has(cell) and (not local.has(cell) or (not overview and not MODEL.is_underground(int(local.get(cell,0))) and (floors.is_empty() or cell.y>floors[floor_index]))):
			continue
		draw_circle(_screen(pos-Vector3.UP*0.7),4.5,Color("#ed9e86"))

func _fit_overview() -> void:
	_fit_geometry(false)

func _fit_geometry(only_tunnel: bool) -> void:
	if geometry.is_empty():
		return
	var lo:=Vector2(INF,INF)
	var hi:=Vector2(-INF,-INF)
	for tile in geometry:
		if only_tunnel and not tunnel.has(tile.cell):
			continue
		for corner in tile.corners:
			var point:=MODEL.project(corner,focus,yaw,1.0)
			lo=lo.min(point)
			hi=hi.max(point)
	var extent:=hi-lo
	zoom=clampf(minf(maxf(100.0,size.x-80.0)/maxf(1.0,extent.x),maxf(100.0,size.y-220.0)/maxf(1.0,extent.y)),1.0,20.0)
	pan=-(lo+hi)*0.5*zoom
	queue_redraw()

func _refresh_tunnel() -> void:
	tunnel.clear()
	if current_seed is Vector3i:
		tunnel=MODEL.tunnel_component(known,current_seed)

func _fit_tunnel() -> void:
	if tunnel.is_empty():
		return
	_fit_geometry(true)

func _zoom_by(factor: float) -> void:
	zoom=clampf(zoom*factor,1.0,24.0)
	queue_redraw()

## Installed after the native creator editor is authorized, never created
## for ordinary players. The collapsed entry exists only inside this map.
func install_admin_panel(editor:Node3D)->void:
	if not editor.enabled or is_instance_valid(admin_toggle):
		return
	admin_editor=editor
	admin_toggle=_button(self,"GM Tools",_toggle_admin_panel)
	admin_toggle.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	admin_toggle.offset_left=-120
	admin_toggle.offset_right=-24
	admin_toggle.offset_top=66
	admin_toggle.offset_bottom=98
	admin_panel=PanelContainer.new()
	admin_panel.mouse_filter=Control.MOUSE_FILTER_STOP
	add_child(admin_panel)
	admin_panel.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	admin_panel.offset_left=-310
	admin_panel.offset_right=-24
	admin_panel.offset_top=104
	admin_panel.anchor_bottom=1.0
	admin_panel.offset_bottom=-80
	var style:=StyleBoxFlat.new()
	style.bg_color=Color(0.09,0.12,0.16,0.97)
	style.border_color=Color("#536d85")
	style.set_border_width_all(1)
	style.set_corner_radius_all(6)
	style.content_margin_left=12
	style.content_margin_right=12
	style.content_margin_top=10
	style.content_margin_bottom=10
	admin_panel.add_theme_stylebox_override("panel",style)
	var scroll:=ScrollContainer.new()
	scroll.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED
	scroll.vertical_scroll_mode=ScrollContainer.SCROLL_MODE_AUTO
	admin_panel.add_child(scroll)
	var stack:=VBoxContainer.new()
	stack.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	stack.add_theme_constant_override("separation",8)
	scroll.add_child(stack)
	var title:=Label.new()
	title.text="ADMIN  /  MOVEMENT"
	title.add_theme_color_override("font_color",Color("#a9d9ff"))
	stack.add_child(title)
	admin_status=Label.new()
	stack.add_child(admin_status)
	var modes:=HBoxContainer.new()
	stack.add_child(modes)
	admin_fly=_button(modes,"Fly",func():_admin_action("fly"))
	admin_noclip=_button(modes,"Noclip",func():_admin_action("noclip"))
	admin_fly.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	admin_noclip.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	var speed_title:=Label.new()
	speed_title.text="Movement multiplier"
	stack.add_child(speed_title)
	var speeds:=HBoxContainer.new()
	stack.add_child(speeds)
	for multiplier in [1,2,5,10]:
		var button:=_button(speeds,"%dx"%multiplier,_admin_action.bind("speed",str(multiplier)))
		button.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	admin_land=_button(stack,"Land safely",func():_admin_action("land"))
	admin_return=_button(stack,"Return to grounded start",func():_admin_action("return"))
	admin_cancel=_button(stack,"Cancel return",func():_admin_action("cancel"))
	var save_button:=_button(stack,"Save world",_admin_save_world)
	save_button.custom_minimum_size.y=44
	if game.water_enabled and game.touch_enabled:
		var water_button:=_button(stack,"Toggle experimental water tools",_admin_toggle_water)
		water_button.custom_minimum_size.y=44
	var hint:=Label.new()
	hint.text="Close map to move. Hold UP / DOWN." if game.touch_enabled else "Close map to move. Space ↑ · Ctrl ↓"
	hint.add_theme_font_size_override("font_size",12)
	hint.add_theme_color_override("font_color",Color("#aebbc8"))
	stack.add_child(hint)
	admin_feedback=Label.new()
	admin_feedback.custom_minimum_size.x=220
	admin_feedback.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	admin_feedback.add_theme_font_size_override("font_size",13)
	admin_feedback.add_theme_color_override("font_color",Color("#a9d9ff"))
	stack.add_child(admin_feedback)
	if game.touch_enabled:
		admin_toggle.custom_minimum_size.y=36
		for button in [admin_fly,admin_noclip,admin_land,admin_return,admin_cancel]:
			button.custom_minimum_size.y=44
		for button in speeds.get_children():
			button.custom_minimum_size.y=44
	admin_panel.hide()

func _toggle_admin_panel()->void:
	if not is_instance_valid(admin_editor) or not admin_editor.enabled:
		return
	admin_panel.visible=not admin_panel.visible
	_update_admin_panel()

func _admin_action(action:String,argument:String="")->void:
	if not is_instance_valid(admin_editor) or not admin_editor.enabled:
		return
	admin_feedback.text=admin_editor.map_admin_action(action,argument)
	_update_admin_panel()

func _update_admin_panel()->void:
	if not is_instance_valid(admin_panel) or not admin_panel.visible:
		return
	if not is_instance_valid(admin_editor) or not admin_editor.enabled:
		admin_panel.hide()
		admin_toggle.hide()
		return
	var travel=game.admin_travel
	admin_status.text=travel.status()
	admin_fly.text="Fly on" if travel.mode=="walk" else "Fly off"
	admin_noclip.text="Noclip off" if travel.mode=="noclip" else "Noclip on"
	admin_fly.disabled=travel.returning or not game._admin_command_ready()
	admin_noclip.disabled=admin_fly.disabled
	admin_land.disabled=not travel.active() or travel.returning
	admin_return.disabled=admin_land.disabled
	admin_cancel.visible=travel.returning

func _process(_delta:float)->void:
	if visible and is_instance_valid(admin_panel) and admin_panel.visible:
		_update_admin_panel()

func _admin_save_world()->void:
	if not is_instance_valid(admin_editor) or not admin_editor.enabled or not game._admin_command_ready():
		return
	game._save(false)
	admin_feedback.text="Save requested"

func _admin_toggle_water()->void:
	if not is_instance_valid(admin_editor) or not admin_editor.enabled:
		return
	game.hud.mobile_water_tools=not game.hud.mobile_water_tools
	admin_feedback.text="Water tools "+("enabled" if game.hud.mobile_water_tools else "hidden")
