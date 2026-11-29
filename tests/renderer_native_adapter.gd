extends SceneTree
const CITY=preload("res://scripts/world/city_lab_mesher.gd")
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
	var baseline:=MESHER.new()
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
		if available:
			var direct:=m._native_packed(voxels,"terrain")
			check(not direct.is_empty(),"Native v2 packed path missing")
			if not direct.is_empty():
				check(MESHER.unpack_quads(direct.quads)==expected and direct.exposed==exposed,"Packed record parity")
				var city:=CITY.new()
				city.set_architecture("terrain")
				check(direct.packed_arrays==city.packed_arrays({"quads":expected}),"Exact packed attributes/index parity case %d"%i)
				city.set_architecture("goblin")
				check(m.section_arrays(direct,"goblin")==city.packed_arrays({"quads":expected}),"Palette fallback parity")
				check(m.section_arrays(direct,"terrain")==direct.packed_arrays,"Direct publication arrays")
				# Matched complete CPU geometry preparation: old native nested
				# quads + Godot packed array construction vs direct native buffers.
				var nested_samples: Array[float]=[]
				var direct_samples: Array[float]=[]
				for repetition in 5:
					var start:=Time.get_ticks_usec()
					for trial in 5:
						var legacy:=m._selected_greedy(voxels)
						m.prepare_render_arrays(legacy,"terrain")
					nested_samples.append(float(Time.get_ticks_usec()-start)/5.0)
					start=Time.get_ticks_usec()
					for trial in 5: m._native_packed(voxels,"terrain")
					direct_samples.append(float(Time.get_ticks_usec()-start)/5.0)
				nested_samples.sort()
				direct_samples.sort()
				print("NATIVE DIRECT AB case=%d quads=%d nested_us=%.1f direct_us=%.1f" % [i,n,nested_samples[2],direct_samples[2]])
		var old_samples: Array[float]=[]
		var new_samples: Array[float]=[]
		for repetition in 5:
			var started:=Time.get_ticks_usec()
			for trial in 20: baseline._selected_greedy(voxels)
			old_samples.append(float(Time.get_ticks_usec()-started)/20.0)
			started=Time.get_ticks_usec()
			for trial in 20: m._selected_greedy(voxels)
			new_samples.append(float(Time.get_ticks_usec()-started)/20.0)
		old_samples.sort()
		new_samples.sort()
		print("NATIVE ADAPTER AB case=%d native=%s quads=%d gd_us=%.1f selected_us=%.1f" % [i,available,n,old_samples[2],new_samples[2]])
	m.configure_native(false)
	var empty:=PackedByteArray()
	empty.resize(5832)
	check(not m._selected_greedy(empty).native_greedy,"Opt-out not respected")
	print("NATIVE ADAPTER RESULT: %d failures" % failures)
	quit(1 if failures else 0)
