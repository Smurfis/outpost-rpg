extends Node3D
## Local PC GM tool. No network authority. One bounded durable transaction
## per command, with session-local undo. Preview visuals own no collision.
const RULES=preload("res://scripts/world/native_creator_rules.gd")
const CATALOG=preload("res://scripts/world/voxel_block_catalog.gd")
var game:Node
var enabled:=false
var first:Variant=null
var second:Variant=null
var captured:Variant=null
var last_batch:Array=[]
var pos1_marker:Node3D
var pos2_marker:Node3D
var region_marker:Node3D
var line:LineEdit
var result:Label
var tooltip:Label
var ttl:=0.0
var clock:=0.0

func setup(world:Node,allow:bool)->void:
	game=world
	enabled=allow
	pos1_marker=_marker(Color(0.10,0.45,1.0,0.30))
	pos2_marker=_marker(Color(1.0,0.12,0.18,0.30))
	region_marker=_marker(Color(0.34,0.72,1.0,0.085))
	var layer:=CanvasLayer.new()
	layer.layer=30
	add_child(layer)
	var root:=Control.new()
	layer.add_child(root)
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter=Control.MOUSE_FILTER_IGNORE
	line=LineEdit.new()
	root.add_child(line)
	line.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	line.offset_top=-43
	line.offset_bottom=-9
	line.offset_left=16
	line.offset_right=-16
	line.placeholder_text=".edit help  |  .admin help  |  .speed 1-10"
	line.max_length=256
	line.add_theme_font_size_override("font_size",17)
	line.text_submitted.connect(_submit)
	line.gui_input.connect(_line_input)
	line.hide()
	result=Label.new()
	root.add_child(result)
	result.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	result.offset_top=-76
	result.offset_bottom=-44
	result.offset_left=16
	result.offset_right=-16
	result.mouse_filter=Control.MOUSE_FILTER_IGNORE
	result.add_theme_color_override("font_color",Color("#84caff"))
	result.add_theme_color_override("font_outline_color",Color.BLACK)
	result.add_theme_constant_override("outline_size",4)
	result.add_theme_font_size_override("font_size",15)
	result.hide()
	tooltip=Label.new()
	root.add_child(tooltip)
	tooltip.mouse_filter=Control.MOUSE_FILTER_IGNORE
	tooltip.add_theme_font_size_override("font_size",12)
	tooltip.add_theme_color_override("font_color",Color("#d7d7d7"))
	var style:=StyleBoxFlat.new()
	style.bg_color=Color(0.18,0.18,0.20,0.88)
	style.content_margin_left=6
	style.content_margin_right=6
	style.content_margin_top=3
	style.content_margin_bottom=3
	tooltip.add_theme_stylebox_override("normal",style)
	tooltip.hide()
	if enabled:
		game.hud.expanded_map.install_admin_panel(self)

func _marker(color:Color)->Node3D:
	var marker:=Node3D.new()
	add_child(marker)
	var mesh:=BoxMesh.new()
	mesh.size=Vector3.ONE*1.012
	var body:=MeshInstance3D.new()
	body.mesh=mesh
	body.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var material:=StandardMaterial3D.new()
	material.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
	material.albedo_color=color
	material.cull_mode=BaseMaterial3D.CULL_DISABLED
	body.material_override=material
	marker.add_child(body)
	var wire:=ImmediateMesh.new()
	var points:Array[Vector3]=[Vector3(-0.5,-0.5,-0.5),Vector3(0.5,-0.5,-0.5),Vector3(0.5,-0.5,0.5),Vector3(-0.5,-0.5,0.5),Vector3(-0.5,0.5,-0.5),Vector3(0.5,0.5,-0.5),Vector3(0.5,0.5,0.5),Vector3(-0.5,0.5,0.5)]
	wire.surface_begin(Mesh.PRIMITIVE_LINES)
	for edge:Vector2i in [Vector2i(0,1),Vector2i(1,2),Vector2i(2,3),Vector2i(3,0),Vector2i(4,5),Vector2i(5,6),Vector2i(6,7),Vector2i(7,4),Vector2i(0,4),Vector2i(1,5),Vector2i(2,6),Vector2i(3,7)]:
		wire.surface_add_vertex(points[edge.x]*1.014)
		wire.surface_add_vertex(points[edge.y]*1.014)
	wire.surface_end()
	var border:=MeshInstance3D.new()
	border.mesh=wire
	border.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var ink:=StandardMaterial3D.new()
	ink.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
	ink.albedo_color=Color(color.r,color.g,color.b,1.0)
	border.material_override=ink
	marker.add_child(border)
	marker.hide()
	return marker

func is_open()->bool:
	return is_instance_valid(line) and line.visible

func handle_input(event:InputEvent)->bool:
	if not enabled or game.touch_enabled or not is_instance_valid(line):
		return false
	if is_open():
		return true
	if not event is InputEventKey or not event.pressed or event.echo or event.physical_keycode!=KEY_ENTER:
		return false
	if not game._admin_command_ready() or game._touch_modal():
		return false
	var hit=game._target(game._aim_screen())
	captured=hit.position if hit!=null else null
	game._cancel_mining()
	line.clear()
	line.show()
	line.grab_focus()
	return true

func _line_input(event:InputEvent)->void:
	if event is InputEventKey and event.pressed and event.physical_keycode==KEY_ESCAPE:
		line.release_focus()
		line.hide()
		line.accept_event()

func _submit(raw:String)->void:
	line.release_focus()
	line.hide()
	result.text=execute(raw)
	result.show()
	ttl=6.0

func _process(delta:float)->void:
	if not is_instance_valid(tooltip):
		return
	ttl=maxf(0.0,ttl-delta)
	result.visible=ttl>0.0
	clock+=delta
	if clock<0.1:
		return
	clock=0.0
	tooltip.hide()
	if game.touch_enabled or not game.native_combat_ready() or game._touch_modal() or is_open() or not Input.is_physical_key_pressed(KEY_SHIFT):
		return
	var hit=game._target(game._aim_screen())
	if hit==null or not game._editable(hit.position):
		return
	var id:int=game.tool.get_voxel(hit.position)
	tooltip.text="%s  |  #%d"%[CATALOG.command_key(id),id]
	tooltip.reset_size()
	var mouse:=get_viewport().get_mouse_position()+Vector2(13,19)
	var screen:=get_viewport().get_visible_rect().size
	tooltip.position=Vector2(clampf(mouse.x,0.0,maxf(0.0,screen.x-tooltip.size.x)),clampf(mouse.y,0.0,maxf(0.0,screen.y-tooltip.size.y)))
	tooltip.show()

func _refresh_selection()->void:
	pos1_marker.visible=first!=null
	pos2_marker.visible=second!=null
	region_marker.visible=first!=null and second!=null
	if first!=null:
		pos1_marker.position=Vector3(first)+Vector3.ONE*0.5
	if second!=null:
		pos2_marker.position=Vector3(second)+Vector3.ONE*0.5
	if region_marker.visible:
		var b:=RULES.bounds(first,second)
		region_marker.position=Vector3(b.lo)+Vector3(b.size)*0.5
		region_marker.scale=Vector3(b.size)
		region_marker.visible=b.volume<=RULES.MAX_VOLUME and b.size.x<=13 and b.size.y<=13 and b.size.z<=13

func execute(raw:String)->String:
	if not enabled or not game._admin_command_ready() or game._touch_modal():
		return "GM Editing disabled or world busy"
	var words:=raw.strip_edges().to_lower().split(" ",false)
	if words.is_empty():
		return ""
	var command:=words[0]
	words.remove_at(0)
	if command in [".fly",".noclip",".speed",".admin"]:
		if command==".admin":
			if words.is_empty():
				return game.admin_travel.command("help")
			command="."+words[0]
			words.remove_at(0)
		if words.size()>1:
			return "Use .admin help"
		return game.admin_travel.command(command.trim_prefix("."),words[0] if not words.is_empty() else "")
	if game.admin_travelling():
		return "Land before using Editing commands"
	if command==".sel":
		if words.size()!=1 or words[0] not in ["info","clear"]:
			return "Usage: .sel info|clear"
		command=words[0]
		words.remove_at(0)
	elif command==".edit":
		if words.is_empty():
			command="help"
		else:
			command=words[0]
			words.remove_at(0)
	else:
		command=command.trim_prefix(".")
	match command:
		"help":
			return "Editing: .edit pos1|pos2|info|clear|fill|walls|replace|undo   Movement: .admin help"
		"pos1","pos2":
			if not words.is_empty() or captured==null or not game._editable(captured) or not game._in_reach(captured):
				return "Aim at a loaded voxel within reach, then press Enter"
			if command=="pos1":
				first=captured
			else:
				second=captured
			_refresh_selection()
			return command+" = "+str(captured)
		"clear":
			first=null
			second=null
			_refresh_selection()
			return "Selection cleared"
		"info":
			if first==null or second==null:
				return "Select both corners first"
			var b:=RULES.bounds(first,second)
			return "%s  |  %d voxels (max %d)"%[str(b.size),b.volume,RULES.MAX_VOLUME]
		"undo":
			if last_batch.is_empty():
				return "No session edit to undo"
			var undo:Array=[]
			for entry in last_batch:
				undo.append({"cell":entry.cell,"before":entry.after,"after":entry.before})
			var reply:String=game.creator_batch(undo)
			if reply.begins_with("Saving "):
				last_batch.clear()
			return reply
		"fill","walls","replace":
			return _edit(command,words)
	return "Unknown command. .edit help"

func _edit(command:String,words:PackedStringArray)->String:
	if first==null or second==null:
		return "Select both corners first"
	var b:=RULES.bounds(first,second)
	if b.volume>RULES.MAX_VOLUME or b.size.x>13 or b.size.y>13 or b.size.z>13:
		return "Selection too large (128 cells, max 13 per axis)"
	var source:Array=[]
	if command=="replace":
		if words.size()<2:
			return "Usage: .edit replace dirt,stone wood"
		source=RULES.pattern(words[0])
		if source.is_empty() or words[0].contains("%"):
			return "Invalid source list"
		words.remove_at(0)
	var pattern:=RULES.pattern("".join(words))
	if pattern.is_empty():
		return "Use block names or 70%stone,30%dirt (total 100%)"
	var cells:Array=[]
	var seed:int=game.ledger.state.seq
	for y in range(b.lo.y,b.hi.y+1):
		for z in range(b.lo.z,b.hi.z+1):
			for x in range(b.lo.x,b.hi.x+1):
				var p:=Vector3i(x,y,z)
				if command=="walls" and x!=b.lo.x and x!=b.hi.x and z!=b.lo.z and z!=b.hi.z:
					continue
				if not game._editable(p) or not game._in_reach(p) or game._camp_occupies(p):
					return "Selection includes unloaded, distant or protected cell"
				var before:int=game.tool.get_voxel(p)
				if command=="replace":
					var found:=false
					for entry in source:
						found=found or entry.id==before
					if not found:
						continue
				var after:=RULES.choose(pattern,p,seed)
				if before!=after:
					cells.append({"cell":p,"before":before,"after":after})
	var reply:String=game.creator_batch(cells)
	if reply.begins_with("Saving "):
		last_batch=cells.duplicate(true)
	return reply

## Map panel shares command authorization. It may operate while the map is
## open but cannot route Editing commands or bypass the ordinary GM gate.
func map_admin_action(action:String,argument:String="")->String:
	if not enabled or not game._diorama_open() or game._dialogue_open() or game._portal_modal() or not game.portal_channel.is_empty():
		return "GM panel unavailable"
	if action not in ["fly","noclip","land","return","cancel","speed"]:
		return "Unknown movement action"
	return game.admin_travel.command(action,argument)
