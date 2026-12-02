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

# Rectangular padded buffers also serve the original 12-block island
# chunks. Keep the exact same native library and public coordinate API.
func _native_mesh(padded:PackedByteArray,size:Vector3i)->Mesh:
	if unavailable or padded.size()!=size.x*size.y*size.z: return null
	if native_mesher==null and not configure(): return null
	var buffer=ClassDB.instantiate("VoxelBuffer")
	buffer.create(size.x,size.y,size.z)
	buffer.fill(0,0)
	for z:int in range(size.z):
		for x:int in range(size.x):
			var y:int=0
			while y<size.y:
				var value:int=padded[(y*size.z+z)*size.x+x]
				if value>7: return null
				var end:int=y+1
				while end<size.y and int(padded[(end*size.z+z)*size.x+x])==value: end+=1
				if value!=0: buffer.fill_area(value,Vector3i(x,y,z),Vector3i(x+1,end,z+1),0)
				y=end
	return native_mesher.call("build_mesh",buffer,materials) as Mesh

func build_collision(padded:PackedByteArray,quads:Variant)->ConcavePolygonShape3D:
	attempts+=1
	var mesh:Mesh=_native_mesh(padded,Vector3i.ONE*PAD)
	if mesh==null or not exact_faces(mesh.get_faces(),quads):
		rejected+=1
		return null
	var shape:ConcavePolygonShape3D=mesh.create_trimesh_shape()
	if shape!=null: accepted+=1
	else: rejected+=1
	return shape

# The original island mesher splits roof and ground into distinct pick
# shapes. Keep that exact partition and world coordinates, even though
# Voxel Tools meshes their shared occupancy in a single native buffer.
func _triangle_key(a:Vector3,b:Vector3,c:Vector3)->Vector4i:
	var cross:Vector3=(b-a).cross(c-a)
	var face:int=MESHER.NORMALS.find(Vector3i(cross.round()))
	var cell:=Vector3i(((a+b+c)/3.0-cross*0.01).floor())
	return _face_key(face,cell)

func build_island_collision(columns:PackedInt64Array,width:int,bedrock:int,origin:Vector2i,reference:Array[PackedVector3Array])->Array[ConcavePolygonShape3D]:
	attempts+=1
	var stride:int=width+2
	if unavailable or columns.size()!=stride*stride: return []
	if native_mesher==null and not configure(): return []
	var height:int=0
	for column:int in columns:
		var bits:int=column
		var count:int=0
		while bits>0:
			count+=1
			bits>>=1
		height=maxi(height,count)
	if height<=0 or height>62: return []
	var size:=Vector3i(stride,height+2,stride)
	var padded:=PackedByteArray()
	padded.resize(size.x*size.y*size.z)
	for x:int in range(stride):
		for z:int in range(stride):
			var bits:int=columns[x*stride+z]
			var y:int=1
			while bits>0:
				if bits&1: padded[(y*stride+z)*stride+x]=1
				bits>>=1
				y+=1
	var offset:=Vector3(origin.x,bedrock,origin.y)
	var owners:Dictionary={}
	var quads:Array=[]
	# Reference faces are integer unit quads, with exactly two triangles.
	for part:int in range(reference.size()):
		var faces:PackedVector3Array=reference[part]
		if faces.size()%6!=0:
			rejected+=1
			return []
		for i:int in range(0,faces.size(),6):
			var key:Vector4i=_triangle_key(faces[i]-offset,faces[i+1]-offset,faces[i+2]-offset)
			if key.x<0 or owners.has(key) or _triangle_key(faces[i+3]-offset,faces[i+4]-offset,faces[i+5]-offset)!=key:
				rejected+=1
				return []
			owners[key]=part
			var cell:=Vector3i(key.y,key.z,key.w)
			var plane:int=cell.x if key.x<2 else cell.y if key.x<4 else cell.z
			var u:int=cell.z if key.x<2 else cell.x
			var v:int=cell.z if key.x>=2 and key.x<4 else cell.y
			quads.append([Vector3i(key.x,plane,0),u,v,1,1])
	var mesh:Mesh=_native_mesh(padded,size)
	if mesh==null:
		rejected+=1
		return []
	var native_faces:PackedVector3Array=mesh.get_faces()
	if not exact_faces(native_faces,quads):
		rejected+=1
		return []
	var partitions:Array[PackedVector3Array]=[]
	for part:int in range(reference.size()): partitions.append(PackedVector3Array())
	for i:int in range(0,native_faces.size(),3):
		# Native mesh triangles use Godot clockwise winding, whereas the
		# legacy island reference has its own outward-face convention.
		var key:Vector4i=_triangle_key(native_faces[i],native_faces[i+2],native_faces[i+1])
		if not owners.has(key):
			rejected+=1
			return []
		var part:int=owners[key]
		var points:PackedVector3Array=partitions[part]
		for j:int in range(3): points.append(native_faces[i+j]+offset)
		partitions[part]=points
	var result:Array[ConcavePolygonShape3D]=[]
	for points:PackedVector3Array in partitions:
		if points.is_empty():
			rejected+=1
			return []
		var shape:=ConcavePolygonShape3D.new()
		shape.backface_collision=true
		shape.set_faces(points)
		result.append(shape)
	accepted+=1
	return result
