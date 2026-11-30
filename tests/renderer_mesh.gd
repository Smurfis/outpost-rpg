extends SceneTree
const CITY = preload("res://scripts/world/city_lab_mesher.gd")
const MESHER = preload("res://scripts/world/voxel_section_mesher.gd")
const STORE = preload("res://scripts/world/voxel_section_store.gd")
var failures := 0

func _initialize() -> void:
	call_deferred("_run")

func check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		push_error(message)

# Independent reference: old global lookup for center + six face slabs.
func reference(store: STORE,s: Vector3i,cut: bool) -> PackedByteArray:
	var out := PackedByteArray()
	out.resize(18*18*18)
	for y in range(-1,17):
		for z in range(-1,17):
			for x in range(-1,17):
				var outside := int(x<0 or x>=16)+int(y<0 or y>=16)+int(z<0 or z>=16)
				if outside>1: continue
				var gx:=s.x*16+x
				var gy:=s.y*16+y
				var gz:=s.z*16+z
				if cut:
					var floors: PackedInt32Array=store.city_floors.get(STORE.section_key_at(gx,gy,gz),PackedInt32Array())
					if not floors.is_empty() and gy>=floors[(gz&15)*16+(gx&15)]+2: continue
				out[(y+1)*324+(z+1)*18+x+1]=store.voxel_at_xyz(gx,gy,gz)
	return out

# Original coordinate-vector implementation retained only as independent oracle.
func reference_greedy(voxels: PackedByteArray) -> Dictionary:
	var quads: Array = []
	var exposed := 0
	for face in 6:
		var normal: Vector3i = CITY.NORMALS[face]
		var offset := normal.x+normal.y*324+normal.z*18
		for plane in STORE.SIZE:
			var mask := PackedInt32Array()
			mask.resize(STORE.SIZE * STORE.SIZE)
			for v in STORE.SIZE:
				for u in STORE.SIZE:
					var local := MESHER._local(face, plane, u, v)
					var index := (local.y+1)*324+(local.z+1)*18+local.x+1
					var material_id := int(voxels[index])
					if material_id == STORE.AIR or voxels[index+offset] != STORE.AIR:
						continue
					mask[v * STORE.SIZE + u] = material_id
					exposed += 1
			for v in STORE.SIZE:
				for u in STORE.SIZE:
					var material_id := mask[v * STORE.SIZE + u]
					if material_id == STORE.AIR:
						continue
					var width := 1
					while u + width < STORE.SIZE and mask[v * STORE.SIZE + u + width] == material_id:
						width += 1
					var height := 1
					while v + height < STORE.SIZE:
						var full := true
						for du in width:
							if mask[(v + height) * STORE.SIZE + u + du] != material_id:
								full = false
								break
						if not full:
							break
						height += 1
					for dv in height:
						for du in width:
							mask[(v + dv) * STORE.SIZE + u + du] = STORE.AIR
					# Existing city mesher uses zero-based material palette IDs.
					quads.append([Vector3i(face, plane, material_id - 1), u, v, width, height])
	return {"quads":quads,"exposed":exposed}

func _run() -> void:
	var store := STORE.new()
	var s := Vector3i(-3,-2,4)
	var dense := PackedByteArray()
	dense.resize(STORE.VOLUME)
	for i in dense.size(): dense[i]=(i*13+floori(i/17.0))%8
	store.set_generated_dense(s,dense)
	for n: Vector3i in CITY.NORMALS:
		if n==Vector3i.LEFT: continue # Unpublished neighbor with a sparse edit.
		if n==Vector3i.UP: store.set_generated_dense(s+n,dense)
		else: store.set_generated_uniform(s+n,2)
	store.set_edit(s*16+Vector3i(-1,2,5),4)
	store.set_edit(s*16+Vector3i(0,2,5),5)
	store.set_edit(s*16+Vector3i(15,15,15),0)
	store.set_temporary(s*16+Vector3i(16,4,6),true)
	store.set_temporary(s*16+Vector3i(0,2,5),true)
	for n: Vector3i in [Vector3i.ZERO,Vector3i.UP,Vector3i.RIGHT]:
		var k := s+n
		var floors := PackedInt32Array()
		floors.resize(256)
		for i in 256: floors[i]=k.y*16+(i%15)
		store.city_floors[STORE.section_key(k.x,k.y,k.z)]=floors
	var mesher := MESHER.new()
	for cut: bool in [false,true]:
		check(mesher._padded(store,s.x,s.y,s.z,cut)==reference(store,s,cut),"Slab parity failed (cut=%s)" % cut)
	var start := Time.get_ticks_usec()
	for i in 20: reference(store,s,false)
	var old_us := Time.get_ticks_usec()-start
	start=Time.get_ticks_usec()
	for i in 20: mesher._padded(store,s.x,s.y,s.z,false)
	var new_us := Time.get_ticks_usec()-start
	print("SLAB BENCHMARK old/new us per section: %.1f / %.1f" % [old_us/20.0,new_us/20.0])
	for cut: bool in [false,true]:
		var padded:=mesher._padded(store,s.x,s.y,s.z,cut)
		check(mesher._greedy(padded)==reference_greedy(padded),"Greedy geometry parity cut=%s" % cut)
	var empty:=PackedByteArray()
	empty.resize(5832)
	check(mesher._greedy(empty)==reference_greedy(empty),"Empty section parity")
	empty.fill(1)
	check(mesher._greedy(empty)==reference_greedy(empty),"Buried solid parity")
	# Uniform solid interior with air neighbors, exercises all six directions.
	var solid:=PackedByteArray()
	solid.resize(5832)
	for y in 16:
		for z in 16:
			for x in 16: solid[(y+1)*324+(z+1)*18+x+1]=2
	check(mesher._greedy(solid)==reference_greedy(solid),"Solid seam parity")
	var sample:=mesher._padded(store,s.x,s.y,s.z,false)
	start=Time.get_ticks_usec()
	for i in 10: reference_greedy(sample)
	old_us=Time.get_ticks_usec()-start
	start=Time.get_ticks_usec()
	for i in 10: mesher._greedy(sample)
	new_us=Time.get_ticks_usec()-start
	print("GREEDY BENCHMARK old/new us per section: %.1f / %.1f" % [old_us/10.0,new_us/10.0])
	# All 256 AO signatures, both diagonals, all six normals, varied UV2 profiles.
	var quads: Array = []
	for face in 6:
		for signature in 256:
			quads.append([Vector3i(face,signature%16,signature%7),0,0,2,3,signature])
	var city := CITY.new()
	city.set_architecture("terrain")
	var old := city.build_mesh({"quads":quads},false)
	var indexed := city.build_mesh({"quads":quads},true)
	var a := old.surface_get_arrays(0)
	var b := indexed.surface_get_arrays(0)
	var indices: PackedInt32Array = b[Mesh.ARRAY_INDEX]
	check(a[Mesh.ARRAY_VERTEX].size()==quads.size()*6,"Legacy vertex count")
	check(b[Mesh.ARRAY_VERTEX].size()==quads.size()*4 and indices.size()==quads.size()*6,"Indexed vertex/index counts")
	for channel: int in [Mesh.ARRAY_VERTEX,Mesh.ARRAY_NORMAL,Mesh.ARRAY_COLOR,Mesh.ARRAY_TEX_UV,Mesh.ARRAY_TEX_UV2]:
		var ok := true
		for i in indices.size():
			if a[channel][i]!=b[channel][indices[i]]:
				ok=false
				break
		check(ok,"Expanded indexed attributes differ: channel %d" % channel)
	check(old.get_faces()==indexed.get_faces(),"Triangle winding/positions changed")
	var old_shape := old.create_trimesh_shape()
	var new_shape := indexed.create_trimesh_shape()
	check(old_shape!=null and new_shape!=null and old_shape.get_faces()==new_shape.get_faces(),"Collision triangles changed")
	var packed_data: Dictionary={"quads":quads}
	mesher.prepare_render_arrays(packed_data,"terrain")
	var direct:=mesher.publish_mesh(packed_data,"terrain")
	check(direct!=null,"Direct ArrayMesh missing")
	if direct!=null:
		var c:=direct.surface_get_arrays(0)
		for channel: int in [Mesh.ARRAY_VERTEX,Mesh.ARRAY_NORMAL,Mesh.ARRAY_COLOR,Mesh.ARRAY_TEX_UV,Mesh.ARRAY_TEX_UV2,Mesh.ARRAY_INDEX]:
			check(b[channel]==c[channel],"Packed arrays mismatch channel %d" % channel)
		check(indexed.get_faces()==direct.get_faces(),"Packed mesh triangles changed")
		check(indexed.create_trimesh_shape().get_faces()==direct.create_trimesh_shape().get_faces(),"Packed collision changed")
	var fallback:=mesher.publish_mesh(packed_data,"goblin")
	city.set_architecture("goblin")
	var expected:=city.build_mesh({"quads":quads})
	check(fallback.surface_get_arrays(0)==expected.surface_get_arrays(0),"Architecture mismatch fallback")
	print("INDEXED BENCHMARK quads=%d old_vertices=%d new_vertices=%d indices=%d" % [quads.size(),a[Mesh.ARRAY_VERTEX].size(),b[Mesh.ARRAY_VERTEX].size(),indices.size()])
	print("RENDERER MESH RESULT: %d failures" % failures)
	quit(1 if failures else 0)
