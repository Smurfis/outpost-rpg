extends SceneTree
const V=preload("res://scripts/world/voxel_section_visibility.gd")
const STORE=preload("res://scripts/world/voxel_section_store.gd")
const MESHER=preload("res://scripts/world/voxel_section_mesher.gd")
var failures:=0
func _initialize() -> void:
	call_deferred("_run")
func check(ok: bool,msg: String) -> void:
	if not ok:
		failures+=1
		push_error(msg)
func _run() -> void:
	var pad:=PackedByteArray()
	pad.resize(5832)
	check(V.analyze(pad).rows==V.open_rows(),"Air all open")
	pad.fill(1)
	check(V.analyze(pad).rows==PackedInt32Array([0,0,0,0,0,0]),"Solid blocked")
	# Single internal X tunnel. No Y/Z connections.
	for x in 16: pad[8*324+8*18+x+1]=0
	var result:=V.analyze(pad)
	check(result.complete and result.rows==PackedInt32Array([3,3,0,0,0,0]),"X tunnel connectivity")
	check(not V.analyze(pad,false).complete and V.analyze(pad,false).rows==V.open_rows(),"Unknown fail open")
	check(not V.analyze(pad,true,1).complete and V.analyze(pad,true,1).rows==V.open_rows(),"Budget fail open")
	pad[8*324+8*18+8]=1
	check(V.analyze(pad).rows==PackedInt32Array([1,2,0,0,0,0]),"Closed tunnel")
	# Adjacent but isolated boundary faces must not join via packed row wrap.
	pad.fill(1)
	pad[8*324+8*18+16]=0
	pad[8*324+9*18+1]=0
	check(V.analyze(pad).rows==PackedInt32Array([1,2,0,0,0,0]),"Row wrap")
	var store:=STORE.new()
	store.set_generated_uniform(Vector3i.ZERO,1)
	var floors:=PackedInt32Array()
	floors.resize(256)
	floors.fill(2)
	store.city_floors["0:0:0"]=floors
	var m:=MESHER.new()
	check(V.analyze(m._padded(store,0,0,0,false)).rows[2]==0,"Physical roof open")
	check(V.analyze(m._padded(store,0,0,0,true)).rows[2]!=0,"Capped city must open roof")
	print("RENDERER VISIBILITY RESULT: %d failures" % failures)
	quit(1 if failures else 0)
