extends "res://scripts/debug/outpost_natural_voxel_playtest.gd"
## Dedicated evaluation world. Fluid state is intentionally session-only;
## all existing native saves and solid block IDs remain unchanged.
const FLOW = preload("res://scripts/world/voxel_water_flow.gd")
const WATER_MESH = preload("res://scripts/world/voxel_water_surface.gd")
const DEMO := Vector3i(8,4,5)
var water := FLOW.new()
var water_visual: MeshInstance3D
var water_clock := 0.0
var water_test := false
var water_slot := "playtest"
var seeded := false
var water_ticks := 0
var start_ms := 0
var water_status: Label
var phone_move := Vector2.ZERO

func _database_filename() -> String:
	return "water_lab_"+water_slot+".sqlite"

func _journal_folder() -> String:
	return "user://voxel_tools_lab/water_lab_"+water_slot

func _ready() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--water-test-slot="):
			water_test=true
			water_slot=arg.get_slice("=",1)
	if not water_slot.is_valid_identifier() or (water_test and (FileAccess.file_exists("user://voxel_tools_lab/"+_database_filename()) or DirAccess.dir_exists_absolute(_journal_folder()))):
		push_error("Water test requires a fresh isolated slot")
		get_tree().quit(1)
		return
	super._ready()
	if failed:
		return
	water_visual=WATER_MESH.new()
	add_child(water_visual)
	water_status=Label.new()
	water_status.position=Vector2(12,145)
	water_status.mouse_filter=Control.MOUSE_FILTER_IGNORE
	water_status.add_theme_constant_override("outline_size",4)
	label.get_parent().add_child(water_status)
	start_ms=Time.get_ticks_msec()
	if OS.has_feature("voxel_phone_test"):
		get_tree().quit_on_go_back=false
		_make_phone_controls()

func _space(cell: Vector3i) -> int:
	if cell.y< -63 or cell.y>=63:
		return 0
	var sample: Dictionary=terrain_query.sample_cell(cell)
	if sample.status!="loaded":
		return -1
	return 0 if sample.solid or _camp_occupies(cell) else 1

func _physics_process(delta: float) -> void:
	super._physics_process(delta)
	if water_test and (failed or Time.get_ticks_msec()-start_ms>90000):
		push_error("VOXEL WATER NATIVE TEST FAILED: timeout or terrain failure")
		get_tree().quit(1)
		return
	if not active or failed or saving or quitting or recovering_edit or not is_instance_valid(water_visual):
		return
	if not seeded:
		if not water.inject(DEMO,FLOW.CAPACITY,_space):
			return
		seeded=true
	water_clock+=delta
	if water_clock<0.15:
		return
	water_clock=0.0
	var stats:=water.step(_space)
	water_visual.call("refresh",water.levels,_space)
	water_ticks+=1
	water_status.text="WATER LAB | %d units / %d cells | moved %d | FPS %d" % [water.total,water.levels.size(),stats.moved,Engine.get_frames_per_second()] if OS.has_feature("voxel_phone_test") else "WATER LAB | F7 pour at cursor | F6 drain demo | %d units / %d cells | moved %d" % [water.total,water.levels.size(),stats.moved]
	if water_test and water_ticks==1:
		if water.amount(DEMO)!=0 or water.amount(DEMO+Vector3i.DOWN)!=FLOW.CAPACITY:
			push_error("VOXEL WATER NATIVE TEST FAILED: no downward transfer")
			get_tree().quit(1)
			return
	if water_test and water_ticks>=24:
		var sum:=0
		var ok:=water.total==FLOW.CAPACITY and water_visual.mesh!=null
		for cell: Vector3i in water.levels:
			sum+=water.amount(cell)
			ok=ok and _space(cell)==1 and cell.y<DEMO.y and tool.get_voxel(cell)==AIR
		ok=ok and sum==FLOW.CAPACITY and ledger.state.seq==0
		if not ok:
			push_error("VOXEL WATER NATIVE TEST FAILED: conservation, terrain or rendering")
			get_tree().quit(1)
			return
		print("VOXEL WATER NATIVE TEST PASS")
		get_tree().quit(0)

func _unhandled_input(event: InputEvent) -> void:
	if active and not failed and not saving and not recovering_edit and not quitting and event is InputEventKey and event.pressed and not event.echo:
		if event.physical_keycode==KEY_F6:
			water.clear()
			water_visual.call("refresh",water.levels,_space)
			get_viewport().set_input_as_handled()
			return
		if event.physical_keycode==KEY_F7:
			var target = _target(get_viewport().get_mouse_position())
			if target!=null:
				var cell: Vector3i=target.previous_position
				if _in_reach(cell):
					notice="Water poured" if water.inject(cell,FLOW.CAPACITY-water.amount(cell),_space) else "Water cell full or unavailable"
			get_viewport().set_input_as_handled()
			return
	super._unhandled_input(event)

func _placement_error(cell: Vector3i,id: int) -> String:
	if water.amount(cell)>0:
		return "Drain water before placing a block"
	return super._placement_error(cell,id)

func _hop_error(cell: Vector3i,id: int) -> String:
	if water.amount(cell)>0:
		return "Drain water before placing a block"
	return super._hop_error(cell,id)

func _gravity_obstructed(cell: Vector3i) -> bool:
	return water.amount(cell)>0 or super._gravity_obstructed(cell)

# Simple single-finger phone controls for the isolated visual lab.
func _make_phone_controls() -> void:
	var panel:=Control.new()
	panel.mouse_filter=Control.MOUSE_FILTER_IGNORE
	label.get_parent().add_child(panel)
	panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var pad:=GridContainer.new()
	pad.columns=3
	panel.add_child(pad)
	pad.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	pad.offset_left=16
	pad.offset_top=-186
	pad.offset_right=250
	pad.offset_bottom=-12
	for index in range(9):
		var direction:=Vector2.ZERO
		match index:
			1: direction=Vector2.UP
			3: direction=Vector2.LEFT
			5: direction=Vector2.RIGHT
			7: direction=Vector2.DOWN
		if direction==Vector2.ZERO:
			var blank:=Control.new()
			blank.custom_minimum_size=Vector2(68,48)
			pad.add_child(blank)
			continue
		var button:=Button.new()
		button.text=["","UP","","LEFT","","RIGHT","","DOWN",""][index]
		button.custom_minimum_size=Vector2(68,48)
		button.focus_mode=Control.FOCUS_NONE
		pad.add_child(button)
		button.button_down.connect(_phone_direction.bind(direction))
		button.button_up.connect(_phone_direction.bind(Vector2.ZERO))
	var actions:=VBoxContainer.new()
	panel.add_child(actions)
	actions.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	actions.offset_left=-170
	actions.offset_right=-16
	actions.offset_top=-166
	actions.offset_bottom=-12
	for key: String in ["POUR","DRAIN","SAVE & EXIT"]:
		var button:=Button.new()
		button.text=key
		button.custom_minimum_size=Vector2(154,48)
		button.focus_mode=Control.FOCUS_NONE
		actions.add_child(button)
		button.pressed.connect(_phone_action.bind(key))

func _phone_direction(direction: Vector2) -> void:
	phone_move=direction

func _movement_input() -> Vector2:
	return (super._movement_input()+phone_move).limit_length()

func _phone_action(key: String) -> void:
	if not active or failed or saving or quitting or recovering_edit or not is_instance_valid(water_visual):
		return
	match key:
		"DRAIN":
			water.clear()
			water_visual.call("refresh",water.levels,_space)
		"POUR":
			var origin:=Vector3i(player.global_position.floor())+Vector3i.UP*2
			for offset: Vector3i in [Vector3i.RIGHT*2,Vector3i.BACK*2,Vector3i.LEFT*2,Vector3i.FORWARD*2]:
				var cell:=origin+offset
				if water.inject(cell,FLOW.CAPACITY,_space):
					notice="Water poured"
					return
			notice="No loaded empty pour cell nearby"
		"SAVE & EXIT":
			phone_move=Vector2.ZERO
			_save(true)

func _notification(what: int) -> void:
	if what==NOTIFICATION_APPLICATION_PAUSED or what==NOTIFICATION_APPLICATION_FOCUS_OUT:
		phone_move=Vector2.ZERO
	if what==NOTIFICATION_WM_GO_BACK_REQUEST and OS.has_feature("voxel_phone_test"):
		_phone_action("SAVE & EXIT")
		return
	super._notification(what)
