extends Control
## Independent touch fingers: movement, aiming and held actions coexist.
## No synthetic mouse clicks are injected into the world.
var game
var movement:=Vector2.ZERO
var joystick_finger:=-1
var mine_finger:=-1
var shield_finger:=-1
var held_buttons:={}
var buttons:={}
var stick_center:=Vector2.ZERO
var stick_radius:=56.0
var aim_valid:=false
var aim:=Vector2.ZERO
var travel_mode:=false
var material_hold:=0.0
var material_bridge:=false

func setup(world) -> void:
	game=world
	mouse_filter=Control.MOUSE_FILTER_IGNORE

func _ready() -> void:
	resized.connect(_layout)
	_layout()

func _layout() -> void:
	var unit:=clampf(minf(size.x/12.0,size.y/6.4),42.0,66.0)
	stick_radius=unit*0.88
	stick_center=Vector2(unit*1.38,size.y-unit*1.55)
	buttons.clear()
	var keys:=["ascend","descend"] if travel_mode else ["jump","interact","material","shield"]
	# Two rows of building and combat controls above the shared RPG bar.
	for i in range(keys.size()):
		var column:=i%2
		var row:=floori(i/2.0)
		var at:=Vector2(size.x-unit*(2-column)-12.0,size.y-unit*(3.25-row)-12.0)
		buttons[keys[i]]=Rect2(at,Vector2.ONE*(unit-5.0))
	queue_redraw()

func reset() -> void:
	movement=Vector2.ZERO
	joystick_finger=-1
	mine_finger=-1
	shield_finger=-1
	held_buttons.clear()
	material_hold=0.0
	material_bridge=false
	aim_valid=false
	queue_redraw()

func _stick(at: Vector2) -> void:
	movement=((at-stick_center)/stick_radius).limit_length()
	if movement.length()<0.12:
		movement=Vector2.ZERO
	queue_redraw()

func handle_event(event: InputEvent) -> bool:
	if not visible or not is_instance_valid(game):
		return false
	if event is InputEventScreenTouch:
		var index: int=event.index
		if not event.pressed or event.canceled:
			if index==joystick_finger:
				joystick_finger=-1
				movement=Vector2.ZERO
				queue_redraw()
				return true
			if held_buttons.has(index):
				var action: String=held_buttons[index]
				held_buttons.erase(index)
				if action=="mine":
					mine_finger=-1
					game.touch_mining(false)
				elif action=="shield":
					shield_finger=-1
				elif action=="material":
					if not material_bridge and not event.canceled:
						game.queue_touch_action("material")
					material_hold=0.0
					material_bridge=false
				queue_redraw()
				return true
			return false
		if joystick_finger<0 and event.position.distance_to(stick_center)<stick_radius*1.35:
			joystick_finger=index
			_stick(event.position)
			return true
		for action in buttons:
			if not buttons[action].has_point(event.position):
				continue
			if held_buttons.values().has(action):
				return true
			held_buttons[index]=action
			if action=="mine":
				if game.build_mode:
					game.queue_touch_action("break")
				elif aim_valid:
					mine_finger=index
					game.touch_mining(true)
				else:
					game.notice="Tap a target first"
			elif action=="shield":
				shield_finger=index
			elif action=="material":
				material_hold=0.0
				material_bridge=false
			elif action in ["ascend","descend"]:
				pass # Held fingers drive travel directly; never queue gameplay.
			else:
				game.queue_touch_action(action)
			queue_redraw()
			return true
	elif event is InputEventScreenDrag:
		if event.index==joystick_finger:
			_stick(event.position)
			return true
		if held_buttons.has(event.index):
			return true
	return false

func set_aim(at: Vector2) -> void:
	aim=at
	aim_valid=true
	queue_redraw()

func _draw() -> void:
	if not is_instance_valid(game):
		return
	draw_circle(stick_center,stick_radius,Color("#151b2099"))
	draw_arc(stick_center,stick_radius,0,TAU,48,Color("#ad9569bb"),2.0,true)
	draw_circle(stick_center+movement*stick_radius*0.65,stick_radius*0.36,Color("#cbb78bbb"))
	var font:=ThemeDB.fallback_font
	var labels: Dictionary={"mine":"HIT","place":"BUILD","jump":"JUMP","shield":"BLOCK","interact":"USE","material":"MAT","shape":"FORM","rotate":"TURN","edge":"EDGE","torch":"LIGHT","save":"SAVE","ascend":"UP","descend":"DOWN"}
	for action in buttons:
		var rect: Rect2=buttons[action]
		var pressed: bool=held_buttons.values().has(action) or (action=="edge" and game.touch_edge_guard) or (action=="place" and game.build_mode)
		draw_rect(rect,Color("#977b49bb") if pressed else Color("#1c252bcc"))
		draw_rect(rect,Color("#c8aa75bb"),false,1.5)
		var title: String="BREAK" if action=="mine" and game.build_mode else labels[action]
		var width:=font.get_string_size(title,HORIZONTAL_ALIGNMENT_LEFT,-1,13).x
		draw_string(font,rect.get_center()+Vector2(-width*0.5,5),title,HORIZONTAL_ALIGNMENT_LEFT,-1,13,Color("#f7e4ba"))
	if aim_valid:
		draw_arc(aim,11.0,0,TAU,24,Color("#ffe9a6"),1.5,true)
		draw_circle(aim,2.0,Color("#ffe9a6"))

func set_travel_mode(value:bool)->void:
	if travel_mode==value:
		return
	reset()
	travel_mode=value
	_layout()

func travel_vertical()->float:
	if not travel_mode:
		return 0.0
	return float(held_buttons.values().has("ascend"))-float(held_buttons.values().has("descend"))

func _process(delta:float)->void:
	if not visible or travel_mode or not held_buttons.values().has("material"):
		return
	material_hold+=delta
	if material_hold>=0.45 and not material_bridge:
		material_bridge=true
		if game.has_method("_set_build_mode"):
			game._set_build_mode(true)
		queue_redraw()

func bridge_held()->bool:
	return visible and not travel_mode and material_bridge and held_buttons.values().has("material")
