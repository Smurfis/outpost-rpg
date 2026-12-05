extends Control
## Restored RPG adapter for the native prototype's radial material UI.
## Uses the real RPG inventory, never the demo ledger.
const CATALOG=preload("res://scripts/world/voxel_block_catalog.gd")
const ITEMS=["wood","stone","dirt","grass","sand","snow","leaves"]
const IDS=[CATALOG.WOOD,CATALOG.STONE,CATALOG.DIRT,CATALOG.GRASS,CATALOG.SAND,CATALOG.SAND,CATALOG.LEAVES]
var game
const NO_POINTER := -1
const MOUSE_POINTER := -2
var pointer := NO_POINTER
var garden_page:=false
var garden_entry:=false

func garden()->Variant:
	return game.controls.garden_input if is_instance_valid(game) and is_instance_valid(game.controls) else null

func choices()->int:
	return 8 if garden_page or garden_entry else ITEMS.size()

func prepare_open()->void:
	var g:Variant=garden()
	garden_entry=is_instance_valid(g) and g.available()
	garden_page=garden_entry and g.active()
	pointer=NO_POINTER
	queue_redraw()
func setup(world)->void:
	game=world
	mouse_filter=Control.MOUSE_FILTER_STOP
	hide()
func _ready()->void:
	resized.connect(queue_redraw)
	visibility_changed.connect(func(): pointer = NO_POINTER)
func _radius()->float:
	return minf(170.0,minf(size.x,size.y)*0.44)
func _choice(at:Vector2)->int:
	var offset:=at-size*0.5
	if offset.length()<_radius()*0.34 or offset.length()>_radius():
		return -1
	return posmod(floori((offset.angle()+PI*0.5)/TAU*choices()+0.5),choices())
func _gui_input(event:InputEvent)->void:
	if event is InputEventScreenTouch:
		if event.pressed:
			if pointer == NO_POINTER: pointer = event.index
		elif event.index == pointer:
			pointer = NO_POINTER
			if not event.canceled: _pick(event.position)
		accept_event()
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		# Touch owns its own gesture, including platforms that also emit a mouse release.
		if event.device != InputEvent.DEVICE_ID_EMULATION:
			if event.pressed:
				if pointer == NO_POINTER: pointer = MOUSE_POINTER
			elif pointer == MOUSE_POINTER:
				pointer = NO_POINTER
				if not event.canceled: _pick(event.position)
		accept_event()
func _pick(at:Vector2)->void:
	var index:=_choice(at)
	var g:Variant=garden()
	if garden_page:
		hide()
		if index>=0 and is_instance_valid(g): g.select_action(index)
		return
	if garden_entry and index==ITEMS.size():
		if is_instance_valid(g) and g.available():
			garden_page=true
			queue_redraw()
			return
	hide()
	if index>=0:
		if is_instance_valid(g): g.exit_mode()
		if index<ITEMS.size() and is_instance_valid(game.building): game.building.select_material(ITEMS[index])
func _draw()->void:
	if not is_instance_valid(game) or not is_instance_valid(game.building):
		return
	draw_rect(Rect2(Vector2.ZERO,size),Color(0.03,0.05,0.08,0.65))
	var center:=size*0.5
	var radius:=_radius()
	var font:=ThemeDB.fallback_font
	for i in range(choices()):
		var angle:float=-PI*0.5+TAU*float(i)/choices()
		var half:float=TAU/choices()*0.5-0.025
		var points:=PackedVector2Array()
		for j in range(21):
			var a:=lerpf(angle-half,angle+half,float(j)/20.0)
			points.append(center+Vector2.from_angle(a)*radius)
		for j in range(20,-1,-1):
			var a:=lerpf(angle-half,angle+half,float(j)/20.0)
			points.append(center+Vector2.from_angle(a)*radius*0.36)
		var g:Variant=garden()
		var entry:bool=not garden_page and garden_entry and i==ITEMS.size()
		var active:bool=false
		if garden_page: active=is_instance_valid(g) and g.active() and g.option==i
		elif not entry: active=game.building.enabled and game.building.selected_item==ITEMS[i]
		draw_colored_polygon(points,Color("#635638") if active else Color("#29333f"))
		points.append(points[0])
		draw_polyline(points,Color("#d9bd82") if active else Color("#6f8295"),2.0,true)
		var at:=center+Vector2.from_angle(angle)*radius*0.69
		var tint:=Color("#8b684a")
		var caption:String=""
		if garden_page:
			caption=g.LABELS[i] if is_instance_valid(g) else "Garden"
			var item:String=g.ITEMS[i] if is_instance_valid(g) else ""
			if item!="": caption+=" ×"+str(game.inventory.get(item,0))
			tint=Color("#73964f") if i in [3,4,5] else Color("#648bad") if i==2 else Color("#997349")
		elif entry:
			caption="GARDEN"
			tint=Color("#73964f")
		else:
			caption=ITEMS[i].capitalize()+" ×"+str(game.inventory.get(ITEMS[i],0))
			tint=Color("#e5edf4") if ITEMS[i]=="snow" else CATALOG.tint(IDS[i])
		var d:=radius*0.085
		draw_colored_polygon(PackedVector2Array([at+Vector2(-d,-d*0.5),at+Vector2(0,-d),at+Vector2(d,-d*0.5),at]),tint.lightened(0.2))
		draw_colored_polygon(PackedVector2Array([at+Vector2(-d,-d*0.5),at,at+Vector2(0,d),at+Vector2(-d,d*0.5)]),tint)
		draw_colored_polygon(PackedVector2Array([at,at+Vector2(d,-d*0.5),at+Vector2(d,d*0.5),at+Vector2(0,d)]),tint.darkened(0.25))
		draw_string(font,at+Vector2(-font.get_string_size(caption,HORIZONTAL_ALIGNMENT_LEFT,-1,13).x*0.5,d+15),caption,HORIZONTAL_ALIGNMENT_LEFT,-1,13,Color("#f4e9cf"))
	draw_circle(center,radius*0.33,Color("#18222d"))
	draw_string(font,center+Vector2(-25,4),"CANCEL",HORIZONTAL_ALIGNMENT_LEFT,-1,13,Color("#dfc998"))
