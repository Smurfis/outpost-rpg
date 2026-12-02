extends RefCounted
## Pure face preparation from 3D occupancy; neighbouring sections are queried
## for culling. Publish ArrayMesh and physics resources on the main thread.
const Store = preload("res://scripts/world/voxel_section_store.gd")
const CITY_MESHER = preload("res://scripts/world/city_lab_mesher.gd")
const NORMALS: Array[Vector3i] = CITY_MESHER.NORMALS
const VISIBILITY = preload("res://scripts/world/voxel_section_visibility.gd")
const PAD := 18
const PLANE := PAD*PAD
var _native: RefCounted

## Explicit opt-in; no extension resource or class reference when absent.
## Instance belongs exclusively to the existing worker thread.
func configure_native(requested: bool) -> bool:
	_native=null
	if not requested or not ClassDB.class_exists("OutpostNativeMesher"): return false
	var candidate:=ClassDB.instantiate("OutpostNativeMesher") as RefCounted
	if candidate==null or not candidate.has_method("contract_version") or not candidate.has_method("build_greedy"): return false
	if int(candidate.call("contract_version")) not in [1,2]: return false
	_native=candidate
	return true

func _selected_greedy(voxels: PackedByteArray) -> Dictionary:
	if _native!=null and voxels.size()==5832:
		var result: Variant=_native.call("build_greedy",voxels)
		if result is Dictionary and result.get("quads") is Array and result.get("exposed") is int:
			result["native_greedy"]=true
			return result
	var fallback:=_greedy(voxels)
	fallback["native_greedy"]=false
	return fallback

## Optional contract v2: one packed 7-int record per physical quad plus
## pre-sized render buffers. Keep v1 support for installed older artifacts.
func _native_packed(voxels: PackedByteArray,architecture: String) -> Dictionary:
	if _native==null or not _native.has_method("build_packed"): return {}
	var city:=CITY_MESHER.new()
	if architecture!="": city.set_architecture(architecture)
	var profiles:=PackedInt32Array()
	for i in city.palette.size(): profiles.append([8,9,11,10,12,13,15][i] if city.terrain_profiles else i)
	var result: Variant=_native.call("build_packed",voxels,PackedColorArray(city.palette),profiles)
	if not result is Dictionary or not result.get("records") is PackedInt32Array or not result.get("exposed") is int: return {}
	var records: PackedInt32Array=result.records
	if records.size()%7!=0 or records.size()>24576*7: return {}
	var count:=records.size()/7
	if not (result.get("vertices") is PackedVector3Array and result.get("normals") is PackedVector3Array and result.get("colors") is PackedColorArray and result.get("uv") is PackedVector2Array and result.get("uv2") is PackedVector2Array and result.get("indices") is PackedInt32Array): return {}
	if result.vertices.size()!=count*4 or result.normals.size()!=count*4 or result.colors.size()!=count*4 or result.uv.size()!=count*4 or result.uv2.size()!=count*4 or result.indices.size()!=count*6: return {}
	var arrays: Array=[]
	if count>0:
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX]=result.vertices
		arrays[Mesh.ARRAY_NORMAL]=result.normals
		arrays[Mesh.ARRAY_COLOR]=result.colors
		arrays[Mesh.ARRAY_TEX_UV]=result.uv
		arrays[Mesh.ARRAY_TEX_UV2]=result.uv2
		arrays[Mesh.ARRAY_INDEX]=result.indices
	return {"quads":records,"exposed":result.exposed,"native_greedy":true,"native_packed":true,"packed_arrays":arrays,"packed_architecture":architecture}

## Decode only if the publisher needs a different palette or the caller
## explicitly asks for legacy quad objects. Reject malformed records.
static func unpack_quads(records: PackedInt32Array) -> Array:
	var rows: Array=[]
	if records.size()%7!=0: return rows
	for i in range(0,records.size(),7):
		rows.append([Vector3i(records[i],records[i+1],records[i+2]),records[i+3],records[i+4],records[i+5],records[i+6]])
	return rows

# Copy the center and its six face slabs. Resolve section dictionaries
# once per slab instead of constructing global string keys per voxel.
# Corners/edges outside the center are deliberately not needed by this mesher.
func _padded(store: Store,sx: int,sy: int,sz: int,city_view: bool=false) -> PackedByteArray:
	var voxels := PackedByteArray()
	voxels.resize(PAD*PAD*PAD)
	_copy_slab(voxels,store,sx,sy,sz,Vector3i.ZERO,city_view)
	for normal: Vector3i in NORMALS:
		_copy_slab(voxels,store,sx+normal.x,sy+normal.y,sz+normal.z,normal,city_view)
	return voxels

func _copy_slab(voxels: PackedByteArray,store: Store,sx: int,sy: int,sz: int,offset: Vector3i,city_view: bool) -> void:
	var key := Store.section_key(sx,sy,sz)
	var snapshot: Dictionary = store.generated.get(key,{})
	var edits: Dictionary = store.edits.get(key,{})
	var temporary: Dictionary = store.temporary_air.get(key,{})
	var dense: PackedByteArray = snapshot.get("data",PackedByteArray())
	var uniform := int(snapshot.get("uniform",Store.AIR))
	if dense.is_empty() and uniform==Store.AIR and edits.is_empty(): return
	var floors: PackedInt32Array = store.city_floors.get(key,PackedInt32Array()) if city_view else PackedInt32Array()
	var x0 := Store.SIZE-1 if offset.x<0 else 0
	var x1 := 1 if offset.x>0 else Store.SIZE
	var y0 := Store.SIZE-1 if offset.y<0 else 0
	var y1 := 1 if offset.y>0 else Store.SIZE
	var z0 := Store.SIZE-1 if offset.z<0 else 0
	var z1 := 1 if offset.z>0 else Store.SIZE
	var shift := offset*Store.SIZE+Vector3i.ONE
	for y in range(y0,y1):
		for z in range(z0,z1):
			for x in range(x0,x1):
				if not floors.is_empty() and sy*Store.SIZE+y>=floors[z*Store.SIZE+x]+2: continue
				var index := (y*Store.SIZE+z)*Store.SIZE+x
				if temporary.has(index): continue
				var value := uniform if dense.is_empty() else int(dense[index])
				if edits.has(index): value=int(edits[index])
				voxels[(y+shift.y)*PLANE+(z+shift.z)*PAD+x+shift.x]=value

static func _local(face: int, plane: int, u: int, v: int) -> Vector3i:
	if face < 2:
		return Vector3i(plane, v, u)
	if face < 4:
		return Vector3i(u, plane, v)
	return Vector3i(u, v, plane)

func build_data(store: Store, section: Vector3i) -> Dictionary:
	return build_data_xyz(store, section.x, section.y, section.z)

# A solid untouched 16-cube section is one logical macro block (4096
# cells). Only its six exterior planes can contain faces. If all neighbours
# are known uniform sections, emit at most six rectangles without expanding
# a padded array. Unknown neighbours, mixed materials and any local edit
# fall back to exact greedy meshing; no change to occupancy or save IDs.
func _uniform_macro(store:Store,sx:int,sy:int,sz:int)->Dictionary:
	var key:=Store.section_key(sx,sy,sz)
	var center:Dictionary=store.generated.get(key,{})
	if not center.has("uniform") or store.edits.has(key) or store.temporary_air.has(key): return {}
	var id:int=int(center.uniform)
	var quads:Array=[]
	if id==Store.AIR: return {"quads":quads,"exposed":0}
	var exposed:=0
	for face in NORMALS.size():
		var d:Vector3i=NORMALS[face]
		var neighbour:=Store.section_key(sx+d.x,sy+d.y,sz+d.z)
		var state:Dictionary=store.generated.get(neighbour,{})
		if not state.has("uniform") or store.edits.has(neighbour) or store.temporary_air.has(neighbour): return {}
		if int(state.uniform)!=Store.AIR: continue
		var plane:=Store.SIZE-1 if d.x+d.y+d.z>0 else 0
		quads.append([Vector3i(face,plane,id-1),0,0,Store.SIZE,Store.SIZE])
		exposed+=Store.SIZE*Store.SIZE
	return {"quads":quads,"exposed":exposed}

func build_data_xyz(store: Store, sx: int, sy: int, sz: int,city_view: bool=false,native_packed: bool=false,architecture: String="") -> Dictionary:
	var occupancy_started:=Time.get_ticks_usec()
	if not city_view and _native==null and OS.get_environment("OUTPOST_SECTION_VISIBILITY")!="1" and OS.get_environment("OUTPOST_DISABLE_MACRO_MESH")!="1":
		var macro:=_uniform_macro(store,sx,sy,sz)
		if not macro.is_empty():
			macro.merge({"section":[sx,sy,sz],"occupancy_usec":Time.get_ticks_usec()-occupancy_started,"greedy_usec":0,"native_greedy":false,"macro_mesh":true})
			return macro
	var voxels:=_padded(store,sx,sy,sz,city_view)
	var occupancy_usec:=Time.get_ticks_usec()-occupancy_started
	var greedy_started:=Time.get_ticks_usec()
	var geometry:=_native_packed(voxels,architecture) if native_packed else {}
	if geometry.is_empty():
		var key:=Store.section_key(sx,sy,sz)
		var uniform_boundary:bool=not city_view and _native==null and OS.get_environment("OUTPOST_DISABLE_MACRO_MESH")!="1" and store.generated.get(key,{}).has("uniform") and not store.edits.has(key) and not store.temporary_air.has(key)
		if uniform_boundary:
			geometry=_greedy(voxels,true)
			geometry["native_greedy"]=false
			geometry["macro_boundary"]=true
		else: geometry=_selected_greedy(voxels)
	var quads: Variant=geometry.quads
	var exposed: int=geometry.exposed
	var greedy_usec:=Time.get_ticks_usec()-greedy_started
	var result := {"quads": quads, "exposed": exposed, "section": [sx, sy, sz],"occupancy_usec":occupancy_usec,"greedy_usec":greedy_usec,"native_greedy":geometry.native_greedy}
	if geometry.get("macro_boundary",false): result["macro_boundary"]=true
	if geometry.get("native_packed",false):
		result["native_packed"]=true
		result["packed_arrays"]=geometry.packed_arrays
		result["packed_architecture"]=architecture
	if OS.get_environment("OUTPOST_SECTION_VISIBILITY")=="1":
		result["visibility"]=VISIBILITY.analyze(voxels,store.generated.has(Store.section_key(sx,sy,sz)))
	return result

# The same face/plane/row order as the reference. A flat padded index
# advances by precomputed strides instead of allocating Vector3i per cell.
func _greedy(voxels: PackedByteArray, boundary_only:bool=false) -> Dictionary:
	var quads: Array=[]
	var exposed:=0
	var mask:=PackedInt32Array()
	mask.resize(Store.SIZE*Store.SIZE)
	for face in 6:
		var normal: Vector3i=NORMALS[face]
		var offset:=normal.x+normal.y*PLANE+normal.z*PAD
		var plane_stride:=1 if face<2 else PLANE if face<4 else PAD
		var u_stride:=PAD if face<2 else 1
		var v_stride:=PAD if face>=2 and face<4 else PLANE
		var first_plane:int=Store.SIZE-1 if boundary_only and normal.x+normal.y+normal.z>0 else 0
		var end_plane:int=first_plane+1 if boundary_only else Store.SIZE
		for plane in range(first_plane,end_plane):
			mask.fill(Store.AIR)
			var plane_base:=PLANE+PAD+1+plane*plane_stride
			var has_faces:=false
			for v in Store.SIZE:
				var index:=plane_base+v*v_stride
				for u in Store.SIZE:
					var material_id:=int(voxels[index])
					if material_id!=Store.AIR and voxels[index+offset]==Store.AIR:
						mask[v*Store.SIZE+u]=material_id
						exposed+=1
						has_faces=true
					index+=u_stride
			if not has_faces: continue
			for v in Store.SIZE:
				for u in Store.SIZE:
					var material_id := mask[v * Store.SIZE + u]
					if material_id == Store.AIR:
						continue
					var width := 1
					while u + width < Store.SIZE and mask[v * Store.SIZE + u + width] == material_id:
						width += 1
					var height := 1
					while v + height < Store.SIZE:
						var full := true
						for du in width:
							if mask[(v + height) * Store.SIZE + u + du] != material_id:
								full = false
								break
						if not full:
							break
						height += 1
					for dv in height:
						for du in width:
							mask[(v + dv) * Store.SIZE + u + du] = Store.AIR
					# Existing city mesher uses zero-based material palette IDs.
					quads.append([Vector3i(face, plane, material_id - 1), u, v, width, height])
	return {"quads":quads,"exposed":exposed}

func publish_mesh(data: Dictionary, architecture: String = "") -> ArrayMesh:
	if data["quads"].is_empty():
		return null
	if data.quads is PackedInt32Array:
		var arrays:=section_arrays(data,architecture)
		if arrays.is_empty(): return null
		var mesh:=ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
		return mesh
	var mesher := CITY_MESHER.new()
	if architecture != "":
		mesher.set_architecture(architecture)
	for quad in data["quads"]:
		var palette_index: int = (quad[0] as Vector3i).z
		if palette_index < 0 or palette_index >= mesher.palette.size():
			return null
	if data.get("packed_architecture",null)==architecture and data.has("packed_arrays"):
		var arrays: Array=data.packed_arrays
		if not arrays.is_empty():
			var mesh:=ArrayMesh.new()
			mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
			return mesh
	return mesher.build_mesh(data)

func publish_collision(mesh: ArrayMesh) -> ConcavePolygonShape3D:
	return mesh.create_trimesh_shape() if mesh != null else null

## Optional preparation on the existing revisioned worker snapshot. The
## publisher still validates palette and owns GPU/collision allocation.
func prepare_render_arrays(data: Dictionary,architecture: String) -> void:
	if data.quads is PackedInt32Array:
		if data.get("native_packed",false) and data.get("packed_architecture")==architecture: return
		data["packed_arrays"]=section_arrays(data,architecture)
		data["packed_architecture"]=architecture
		return
	var mesher:=CITY_MESHER.new()
	if architecture!="": mesher.set_architecture(architecture)
	for quad in data.quads:
		var palette_index: int=(quad[0] as Vector3i).z
		if palette_index<0 or palette_index>=mesher.palette.size(): return
	data["packed_arrays"]=mesher.packed_arrays(data)
	data["packed_architecture"]=architecture

## Resolve the matching worker arrays or prepare the same pure data locally.
## Never trust a payload generated for a different palette architecture.
func section_arrays(data: Dictionary,architecture: String) -> Array:
	if data["quads"].is_empty(): return []
	if data.quads is PackedInt32Array:
		if data.get("native_packed",false) and data.get("packed_architecture")==architecture: return data.packed_arrays
		var decoded: Dictionary={"quads":unpack_quads(data.quads)}
		return section_arrays(decoded,architecture)
	var mesher:=CITY_MESHER.new()
	if architecture!="": mesher.set_architecture(architecture)
	for quad in data.quads:
		var palette_index: int=(quad[0] as Vector3i).z
		if palette_index<0 or palette_index>=mesher.palette.size(): return []
	if data.get("packed_architecture",null)==architecture and data.has("packed_arrays"):
		var arrays: Array=data.packed_arrays
		if not arrays.is_empty(): return arrays
	return mesher.packed_arrays(data)
