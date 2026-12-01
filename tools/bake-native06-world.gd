extends SceneTree
## Generate on the main thread in CI, never attach a script generator
## to the runtime terrain in the crash-isolation package.
const RULES=preload("res://scripts/debug/native_baked_probe.gd")
const PROFILE=preload("res://scripts/world/voxel_outpost_portal_profile.gd")
const PLAN=preload("res://scripts/world/voxel_native_city_plan.gd")
func _initialize()->void:
	call_deferred("_run")

func _fail(message:String)->void:
	push_error("NATIVE BAKE FAIL: "+message)
	quit(1)

func _buffer():
	var buffer=ClassDB.instantiate("VoxelBuffer")
	buffer.create(16,16,16)
	return buffer

func _generate(p:Vector3i,plan):
	var buffer=_buffer()
	var origin:=p*16
	if not plan.fully_overrides(origin,Vector3i.ONE*16):
		var profile:=PROFILE.new()
		profile.fill_block(buffer,origin)
	if plan.intersects(origin,Vector3i.ONE*16):
		plan.fill_block(buffer,origin)
	return buffer

func _run()->void:
	if not ClassDB.class_exists("VoxelStreamSQLite") or not ClassDB.class_exists("VoxelBuffer"):
		_fail("Missing native voxel library")
		return
	var out:=OS.get_environment("OUTPOST_BAKED_SEED")
	if out.is_empty() or FileAccess.file_exists(out):
		_fail("Seed output must be new")
		return
	var plan:=PLAN.new()
	if not plan.build(PROFILE.new()):
		_fail("Blueprint invalid")
		return
	var stream=ClassDB.instantiate("VoxelStreamSQLite")
	stream.database_path=out
	if Vector3i(stream.get_block_size())!=Vector3i.ONE*16:
		_fail("Unexpected stream block size")
		return
	var count:=0
	for z in range(RULES.MIN_BLOCK.z,RULES.MAX_BLOCK.z):
		for y in range(RULES.MIN_BLOCK.y,RULES.MAX_BLOCK.y):
			for x in range(RULES.MIN_BLOCK.x,RULES.MAX_BLOCK.x):
				var p:=Vector3i(x,y,z)
				stream.save_voxel_block(_generate(p,plan),p,0)
				count+=1
	stream.flush()
	stream=null
	# Reopen the persistent seed, verify every block including air-only
	# chunks and compare complete representative chunks to original formula.
	var verify=ClassDB.instantiate("VoxelStreamSQLite")
	verify.database_path=out
	var found:=ClassDB.class_get_integer_constant("VoxelStream","RESULT_BLOCK_FOUND")
	for z in range(RULES.MIN_BLOCK.z,RULES.MAX_BLOCK.z):
		for y in range(RULES.MIN_BLOCK.y,RULES.MAX_BLOCK.y):
			for x in range(RULES.MIN_BLOCK.x,RULES.MAX_BLOCK.x):
				var p:=Vector3i(x,y,z)
				var buffer=_buffer()
				if verify.load_voxel_block(buffer,p,0)!=found:
					_fail("Missing baked block "+str(p))
					return
	for p:Vector3i in [Vector3i.ZERO,Vector3i(0,-1,0),Vector3i(-1,0,-1),Vector3i(1,-1,0),Vector3i(4,-3,0),Vector3i(7,-2,1),RULES.MIN_BLOCK,RULES.MAX_BLOCK-Vector3i.ONE]:
		var stored=_buffer()
		var expected=_generate(p,plan)
		if verify.load_voxel_block(stored,p,0)!=found:
			_fail("Missing parity block")
			return
		for z in range(16):
			for y in range(16):
				for x in range(16):
					if stored.get_voxel(x,y,z,0)!=expected.get_voxel(x,y,z,0):
						_fail("Terrain parity mismatch "+str(p))
						return
	verify=null
	print("NATIVE BAKE VERIFIED blocks=",count," sha256=",FileAccess.get_sha256(out))
	quit(0)
