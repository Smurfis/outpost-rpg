extends RefCounted
## First native integration seam in the actual RPG. Voxel Tools consumes an
## immutable padded snapshot, never owns a second terrain or edits database.
## The existing renderer keeps its exact palette, cutaway and greedy faces.
## Opt-in only until native Android and performance gates pass.
const MESHER=preload("res://scripts/world/voxel_section_mesher.gd")
const PAD:=18
var native_mesher:RefCounted
var materials:Array[Material]=[]
var attempts:=0
var accepted:=0
var rejected:=0
var unavailable:=false

func configure()->bool:
	for id:String in ["VoxelBuffer","VoxelMesherBlocky","VoxelBlockyLibrary","VoxelBlockyModelEmpty","VoxelBlockyModelCube"]:
		if not ClassDB.class_exists(id) or not ClassDB.can_instantiate(id):
			unavailable=true
			return false
	var library=ClassDB.instantiate("VoxelBlockyLibrary")
	library.add_model(ClassDB.instantiate("VoxelBlockyModelEmpty"))
	for i:int in range(1,8):
		var model=ClassDB.instantiate("VoxelBlockyModelCube")
		model.set_mesh_collision_enabled(0,true)
		library.add_model(model)
	library.bake()
	native_mesher=ClassDB.instantiate("VoxelMesherBlocky") as RefCounted
	native_mesher.set("library",library)
	if int(native_mesher.call("get_minimum_padding"))!=1 or int(native_mesher.call("get_maximum_padding"))!=1:
		native_mesher=null
		unavailable=true
		return false
	materials.append(StandardMaterial3D.new())
	return true

func _face_key(face:int,p:Vector3i)->Vector4i:
	return Vector4i(face,p.x,p.y,p.z)

func _expected(quads:Variant)->Dictionary:
	var expected:Dictionary={}
	var rows:Array=MESHER.unpack_quads(quads) if quads is PackedInt32Array else quads
	for quad in rows:
		var group:Vector3i=quad[0]
		for dv:int in range(int(quad[4])):
			for du:int in range(int(quad[3])):
				var u:int=int(quad[1])+du
				var v:int=int(quad[2])+dv
				var p:=Vector3i(group.y,v,u) if group.x<2 else Vector3i(u,group.y,v) if group.x<4 else Vector3i(u,v,group.y)
				expected[_face_key(group.x,p)]=[]
	return expected

## Reject geometry that disagrees with exact original greedy face coverage.
## Stock blocky mesher supplies two unit triangles per exposed cube face.
func exact_faces(faces:PackedVector3Array,quads:Variant)->bool:
	var expected:Dictionary=_expected(quads)
	if faces.size()!=expected.size()*6: return false
	for i:int in range(0,faces.size(),3):
		var a:Vector3=faces[i]
		var b:Vector3=faces[i+1]
		var c:Vector3=faces[i+2]
		if not a.is_finite() or not b.is_finite() or not c.is_finite(): return false
		if not a.is_equal_approx(a.round()) or not b.is_equal_approx(b.round()) or not c.is_equal_approx(c.round()): return false
		var cross:Vector3=(c-a).cross(b-a)
		if not is_equal_approx(cross.length_squared(),1.0): return false
		var face:int=MESHER.NORMALS.find(Vector3i(cross.round()))
		if face<0: return false
		var p:=Vector3i(((a+b+c)/3.0-cross*0.01).floor())
		var key:Vector4i=_face_key(face,p)
		if not expected.has(key): return false
		var previous:Array=expected[key]
		for point:Vector3 in [a,b,c]:
			var d:Vector3=point-Vector3(p)
			if d.x<0 or d.y<0 or d.z<0 or d.x>1 or d.y>1 or d.z>1: return false
		if previous.is_empty():
			expected[key]=[a,b,c]
		elif previous.size()==3:
			var shared:Array[Vector3]=[]
			for point:Vector3 in [a,b,c]:
				if previous.has(point): shared.append(point)
			if shared.size()!=2 or not is_equal_approx(shared[0].distance_squared_to(shared[1]),2.0): return false
			expected[key]=[true]
		else: return false
	for key in expected:
		if expected[key].size()!=1: return false
	return true

func build_collision(padded:PackedByteArray,quads:Variant)->ConcavePolygonShape3D:
	attempts+=1
	if unavailable or padded.size()!=PAD*PAD*PAD: return null
	if native_mesher==null and not configure(): return null
	var buffer=ClassDB.instantiate("VoxelBuffer")
	buffer.create(PAD,PAD,PAD)
	# Use the public coordinate API: native raw storage order differs from
	# Outpost's x-fastest snapshots. Copy contiguous Y runs per column.
	buffer.fill(0,0)
	for z:int in range(PAD):
		for x:int in range(PAD):
			var y:int=0
			while y<PAD:
				var value:int=padded[(y*PAD+z)*PAD+x]
				if value>7:
					rejected+=1
					return null
				var end:int=y+1
				while end<PAD and int(padded[(end*PAD+z)*PAD+x])==value: end+=1
				if value!=0: buffer.fill_area(value,Vector3i(x,y,z),Vector3i(x+1,end,z+1),0)
				y=end
	var mesh:Mesh=native_mesher.call("build_mesh",buffer,materials) as Mesh
	if mesh==null or not exact_faces(mesh.get_faces(),quads):
		rejected+=1
		return null
	var shape:ConcavePolygonShape3D=mesh.create_trimesh_shape()
	if shape!=null: accepted+=1
	else: rejected+=1
	return shape
