extends RefCounted
## Conservative orthographic, opaque single-face occlusion proof. No depth
## buffer readback, no assumptions about the physical occupancy graph.
const MAX_FACES:=4
const MAX_SCAN:=256
const MAX_SECTIONS:=32
const MAX_PAIRS:=2048
const PIXEL_MARGIN:=2.0
const WORLD_MARGIN:=0.02
const NORMALS: Array[Vector3]=[Vector3.RIGHT,Vector3.LEFT,Vector3.UP,Vector3.DOWN,Vector3.BACK,Vector3.FORWARD]

static func point(face: int,plane: int,u: int,v: int) -> Vector3:
	var f:=plane+1 if face%2==0 else plane
	if face<2: return Vector3(f,v,u)
	if face<4: return Vector3(u,f,v)
	return Vector3(u,v,f)

## Bounded extraction from the actual generated capped quads, including
## native flat records. Pick up to four large rectangles, not guessed boxes.
static func faces_for(quads: Variant) -> Array:
	var result: Array=[]
	var flat: bool=quads is PackedInt32Array
	if not flat and not quads is Array: return result
	var count:=mini(MAX_SCAN,quads.size()/7 if flat else quads.size())
	for i in count:
		var row: Array
		if flat:
			var at:=i*7
			row=[Vector3i(quads[at],quads[at+1],quads[at+2]),quads[at+3],quads[at+4],quads[at+5],quads[at+6]]
		else: row=quads[i]
		if row.size()<5: continue
		var g: Vector3i=row[0]
		var u: int=row[1]
		var v: int=row[2]
		var w: int=row[3]
		var h: int=row[4]
		if g.x<0 or g.x>=6 or g.y<0 or g.y>=16 or u<0 or v<0 or w<=0 or h<=0 or u+w>16 or v+h>16 or w*h<16: continue
		if result.size()==MAX_FACES and w*h<=int(result.back().area): continue
		result.append({"area":w*h,"normal":NORMALS[g.x],"points":PackedVector3Array([point(g.x,g.y,u,v),point(g.x,g.y,u+w,v),point(g.x,g.y,u+w,v+h),point(g.x,g.y,u,v+h)])})
		result.sort_custom(func(a,b): return int(a.area)>int(b.area))
		if result.size()>MAX_FACES: result.pop_back()
	return result

static func projection(camera: Camera3D,points: PackedVector3Array) -> Dictionary:
	var pixels:=PackedVector2Array()
	var near_depth:=INF
	var far_depth:=-INF
	var inverse:=camera.get_camera_transform().affine_inverse()
	for p in points:
		if not p.is_finite(): return {}
		var depth: float=-(inverse*p).z
		if depth<=camera.near+WORLD_MARGIN or depth>=camera.far-WORLD_MARGIN: return {}
		var pixel:=camera.unproject_position(p)
		if not pixel.is_finite(): return {}
		pixels.append(pixel)
		near_depth=minf(near_depth,depth)
		far_depth=maxf(far_depth,depth)
	return {"pixels":pixels,"near":near_depth,"far":far_depth}

static func target_projection(camera: Camera3D,bounds: AABB) -> Dictionary:
	var points:=PackedVector3Array()
	var padded:=bounds.grow(WORLD_MARGIN)
	for i in 8: points.append(padded.get_endpoint(i))
	return projection(camera,points)

static func face_projection(camera: Camera3D,face: Dictionary,transform: Transform3D) -> Dictionary:
	if not transform.basis.is_equal_approx(Basis.IDENTITY): return {}
	var normal: Vector3=face.normal
	if camera.get_camera_transform().basis.z.dot(normal)<=0.001: return {}
	var points:=PackedVector3Array()
	for p: Vector3 in face.points: points.append(transform*p)
	return projection(camera,points)

## Every projected corner must be strictly behind, and strictly within
## every edge of one convex, front-facing opaque quad. Never use unions
## of screen rectangles (which can leave visible holes).
static func covers(target: Dictionary,face: Dictionary) -> bool:
	if target.is_empty() or face.is_empty() or float(target.near)<=float(face.far)+WORLD_MARGIN: return false
	var polygon: PackedVector2Array=face.pixels
	if polygon.size()!=4: return false
	var orientation: float=(polygon[1]-polygon[0]).cross(polygon[2]-polygon[1])
	if absf(orientation)<1.0: return false
	var sign:=1.0 if orientation>0 else -1.0
	for i in 4:
		var edge:=polygon[(i+1)%4]-polygon[i]
		var length:=edge.length()
		if length<1.0: return false
		for p: Vector2 in target.pixels:
			if sign*edge.cross(p-polygon[i])<=PIXEL_MARGIN*length: return false
	return true
