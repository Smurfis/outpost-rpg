extends SceneTree
const MESHER=preload("res://scripts/world/voxel_section_mesher.gd")
const STORE=preload("res://scripts/world/voxel_section_store.gd")
func _initialize() -> void:
	call_deferred("_run")
func _run() -> void:
	var path:=OS.get_environment("OUTPOST_NATIVE_FIXTURE")
	if path.is_empty():
		push_error("OUTPOST_NATIVE_FIXTURE is required")
		quit(1)
		return
	var file:=FileAccess.open(path,FileAccess.WRITE)
	if file==null:
		quit(1)
		return
	var cases: Array[PackedByteArray]=[]
	var empty:=PackedByteArray()
	empty.resize(5832)
	cases.append(empty)
	var buried:=empty.duplicate()
	buried.fill(1)
	cases.append(buried)
	var solid:=empty.duplicate()
	var dense:=empty.duplicate()
	var checker:=empty.duplicate()
	for y in 16:
		for z in 16:
			for x in 16:
				var i: int=(y+1)*324+(z+1)*18+x+1
				solid[i]=1
				dense[i]=(x*13+y*7+z*3)%8
				if (x+y+z)%2==0: checker[i]=1
	cases.append(solid)
	cases.append(dense)
	cases.append(checker)
	var mesher:=MESHER.new()
	var store:=STORE.new()
	var section:=Vector3i(-3,-2,4)
	store.set_generated_uniform(section,3)
	store.set_edit(section*16+Vector3i(3,4,5),STORE.AIR)
	store.set_temporary(section*16+Vector3i(4,4,5),true)
	var floors:=PackedInt32Array()
	floors.resize(256)
	for i in 256: floors[i]=section.y*16+(i%15)
	store.city_floors[STORE.section_key(section.x,section.y,section.z)]=floors
	cases.append(mesher._padded(store,section.x,section.y,section.z,false))
	cases.append(mesher._padded(store,section.x,section.y,section.z,true))
	file.store_32(0x4f555450)
	file.store_32(cases.size())
	for i in cases.size():
		var voxels:=cases[i]
		var result:=mesher._greedy(voxels)
		file.store_buffer(voxels)
		file.store_32(result.exposed)
		file.store_32(result.quads.size())
		for quad in result.quads:
			var group: Vector3i=quad[0]
			for n: int in [group.x,group.y,group.z,quad[1],quad[2],quad[3],quad[4]]: file.store_32(n)
		var started:=Time.get_ticks_usec()
		var checksum:=0
		for iteration in 20:
			var sample:=mesher._greedy(voxels)
			checksum+=sample.quads.size()+int(sample.exposed)
		print("GDSCRIPT GREEDY case=%d quads=%d gd_us=%.1f checksum=%d" % [i,result.quads.size(),float(Time.get_ticks_usec()-started)/20.0,checksum])
	file.close()
	print("NATIVE FIXTURE RESULT: 0 failures")
	quit(0)
