extends SceneTree
const MESHER=preload("res://scripts/world/voxel_section_mesher.gd")
var failures:=0
func _initialize() -> void:
	call_deferred("_run")
func check(ok: bool,msg: String) -> void:
	if not ok:
		failures+=1
		push_error(msg)
func _run() -> void:
	var m:=MESHER.new()
	var available:=m.configure_native(true)
	var required:=OS.get_environment("OUTPOST_REQUIRE_NATIVE")=="1"
	check(not required or available,"Native extension required but missing")
	if OS.get_environment("OUTPOST_REQUIRE_FALLBACK")=="1": check(not available,"No-library fallback fixture unexpectedly loaded native class")
	var f:=FileAccess.open(OS.get_environment("OUTPOST_NATIVE_FIXTURE"),FileAccess.READ)
	check(f!=null,"Fixture missing")
	if f==null:
		quit(1)
		return
	check(f.get_32()==0x4f555450,"Fixture magic")
	var count:=f.get_32()
	for i in count:
		var voxels:=f.get_buffer(5832)
		var exposed:=f.get_32()
		var n:=f.get_32()
		var expected: Array=[]
		for q in n:
			var group:=Vector3i(f.get_32(),f.get_32(),f.get_32())
			expected.append([group,f.get_32(),f.get_32(),f.get_32(),f.get_32()])
		var result:=m._selected_greedy(voxels)
		check(result.quads==expected and result.exposed==exposed,"Selected mesher parity case %d"%i)
		check(result.native_greedy==available,"Unexpected fallback")
		var started:=Time.get_ticks_usec()
		for trial in 20: m._selected_greedy(voxels)
		print("NATIVE ADAPTER case=%d native=%s us=%.1f" % [i,available,float(Time.get_ticks_usec()-started)/20.0])
	m.configure_native(false)
	var empty:=PackedByteArray()
	empty.resize(5832)
	check(not m._selected_greedy(empty).native_greedy,"Opt-out not respected")
	print("NATIVE ADAPTER RESULT: %d failures" % failures)
	quit(1 if failures else 0)
