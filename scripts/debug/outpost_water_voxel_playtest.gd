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
	water_status.text="WATER LAB | F7 pour at cursor | F6 drain demo | %d units / %d cells | moved %d" % [water.total,water.levels.size(),stats.moved]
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
