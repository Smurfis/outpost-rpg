extends "res://scripts/debug/outpost_city_voxel_playtest.gd"
var fixture_slot := ""
var fixture_elapsed := 0.0
var fixture_phase := 0

func _database_filename() -> String:
	return "city_native_"+fixture_slot+".sqlite"

func _journal_folder() -> String:
	return "user://voxel_tools_lab/city_native_"+fixture_slot+"_ledger"

func _ready() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--city-native-slot="):
			fixture_slot = arg.get_slice("=",1)
	if not fixture_slot.is_valid_identifier():
		push_error("City native test requires an isolated slot")
		get_tree().quit(1)
		return
	super._ready()

func _spawn_boars() -> void:
	pass

func _physics_process(delta: float) -> void:
	super._physics_process(delta)
	fixture_elapsed += delta
	if failed or fixture_elapsed>120.0:
		push_error("VOXEL CITY NATIVE TEST FAILED: "+notice)
		get_tree().quit(1)
		return
	if not active or saving:
		return
	var gate := Vector3i(CITY_PLAN.GATE_X,city_snapshot.gate_floor,CITY_PLAN.GATE_Z)
	var at := Vector3(gate)+Vector3(0.5,1.8,0.5)
	if fixture_phase==0:
		viewer.global_position = at
		fixture_phase = 1
		return
	if fixture_phase==1:
		if not terrain.is_area_meshed(AABB(at-Vector3(2,2,2),Vector3(4,4,4))) or not _editable(gate):
			return
		var expected: int = city_snapshot.cells.get(gate,0)
		if expected==0 or tool.get_voxel(gate)!=expected or tool.get_voxel(gate+Vector3i.UP)!=0:
			push_error("Native gate cells differ from WFC snapshot")
			get_tree().quit(1)
			return
		var ray := PhysicsRayQueryParameters3D.create(at,at-Vector3.UP*2.5,1,[player.get_rid()])
		var hit := get_world_3d().direct_space_state.intersect_ray(ray)
		if hit.is_empty() or absf(hit.position.y-float(gate.y+1))>0.15:
			return
		player.global_position=at
		player.velocity=Vector3.ZERO
		viewer.position=Vector3.ZERO
		fixture_phase=2
		return
	if fixture_phase==2:
		_update_cutaway()
		var screen := get_viewport().get_visible_rect().size*0.5
		if not cut_active or _world_ray_origin(screen).y>cut_y+0.01:
			push_error("Native city cutaway/pick origin mismatch")
			get_tree().quit(1)
			return
		cut_requested=false
		_update_cutaway()
		if cut_active or tool.get_voxel(gate)!=city_snapshot.cells.get(gate):
			push_error("Cutaway changed actual voxel data")
			get_tree().quit(1)
			return
		print("VOXEL CITY NATIVE TEST PASS")
		get_tree().quit(0)
