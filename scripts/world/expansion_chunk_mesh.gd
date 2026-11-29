extends RefCounted
## Chunk-local surface mesh. Samples a one-column halo for cliff faces.
const Data = preload("res://scripts/world/expansion_terrain_data.gd")
const LIGHTING = preload("res://scripts/world/voxel_face_lighting.gd")

func _quad(st: SurfaceTool,a: Vector3,b: Vector3,c: Vector3,d: Vector3,col: Color,normal: Vector3, ao: Array = [], material_id: int = 0) -> void:
	var points := [a,b,c,d]
	var flip: bool = not ao.is_empty() and int(ao[0])+int(ao[2]) > int(ao[1])+int(ao[3])
	var order := [0,1,2,0,2,3] if not flip else [0,1,3,1,2,3]
	if (b-a).cross(c-a).dot(normal)>0.0:
		order = [0,2,1,0,3,2] if not flip else [0,3,1,1,3,2]
	for index in order:
		var v: Vector3 = points[index]
		var vertex_color := col
		vertex_color.a = float(ao[index])/3.0 if not ao.is_empty() else 1.0
		st.set_color(vertex_color)
		st.set_normal(normal)
		st.set_uv([Vector2.ZERO,Vector2.RIGHT,Vector2.ONE,Vector2.DOWN][index])
		st.set_uv2(Vector2(float(material_id),0.0))
		st.add_vertex(v)

func _occupied(cells: Dictionary,p: Vector3i) -> bool:
	var sample: Dictionary = cells.get(Vector2i(p.x,p.z),{})
	return not sample.is_empty() and p.y < int(sample["height"])

func _corner(cells: Dictionary,p: Vector3i,face: int,high_u: bool,high_v: bool) -> int:
	var tangent_u: Vector3i = LIGHTING.AXES[face][0] * (1 if high_u else -1)
	var tangent_v: Vector3i = LIGHTING.AXES[face][1] * (1 if high_v else -1)
	var outside: Vector3i = p + LIGHTING.NORMALS[face]
	return LIGHTING.accessibility(_occupied(cells,outside+tangent_u),_occupied(cells,outside+tangent_v),_occupied(cells,outside+tangent_u+tangent_v))

func _top_ao(cells: Dictionary,x: int,z: int,h: int) -> Array:
	# A height column is solid below its surface. Eight cached halo heights
	# cover all four corner samples without twelve 3D occupancy queries.
	var left := _height(cells,x-1,z)>h
	var right := _height(cells,x+1,z)>h
	var front := _height(cells,x,z-1)>h
	var back := _height(cells,x,z+1)>h
	var front_left := _height(cells,x-1,z-1)>h
	var front_right := _height(cells,x+1,z-1)>h
	var back_right := _height(cells,x+1,z+1)>h
	var back_left := _height(cells,x-1,z+1)>h
	if not (left or right or front or back or front_left or front_right or back_right or back_left):
		return [3,3,3,3]
	return [LIGHTING.accessibility(left,front,front_left),LIGHTING.accessibility(right,front,front_right),LIGHTING.accessibility(right,back,back_right),LIGHTING.accessibility(left,back,back_left)]

func _height(cells: Dictionary,x: int,z: int) -> int:
	var key := Vector2i(x,z)
	return int(cells[key]["height"]) if cells.has(key) else -1000000

func _top_ao_grid(grid: PackedInt32Array,x: int,z: int,h: int) -> Array:
	var center := (z+1)*18+x+1
	var left := grid[center-1]>h
	var right := grid[center+1]>h
	var front := grid[center-18]>h
	var back := grid[center+18]>h
	var front_left := grid[center-19]>h
	var front_right := grid[center-17]>h
	var back_right := grid[center+19]>h
	var back_left := grid[center+17]>h
	if not (left or right or front or back or front_left or front_right or back_right or back_left):
		return [3,3,3,3]
	return [LIGHTING.accessibility(left,front,front_left),LIGHTING.accessibility(right,front,front_right),LIGHTING.accessibility(right,back,back_right),LIGHTING.accessibility(left,back,back_left)]

func _side_ao(cells: Dictionary,x: int,z: int,low: int,h: int,face: int) -> Array:
	var base := Vector3i(x,low,z)
	var upper := Vector3i(x,h-1,z)
	return [_corner(cells,base,face,false,false),_corner(cells,upper,face,false,true),_corner(cells,upper,face,true,true),_corner(cells,base,face,true,false)]

func _surface_material(biome: String) -> int:
	match biome:
		"desert", "coast": return 10
		"mountains": return 11
		"snowy_highlands", "tundra": return 12
		"ocean": return 14
	return 8

func _box(st: SurfaceTool,p: Vector3,s: Vector3,col: Color) -> void:
	var a := p
	var b := p+s
	_quad(st,Vector3(a.x,b.y,a.z),Vector3(b.x,b.y,a.z),Vector3(b.x,b.y,b.z),Vector3(a.x,b.y,b.z),col,Vector3.UP)
	_quad(st,Vector3(a.x,a.y,a.z),Vector3(a.x,b.y,a.z),Vector3(a.x,b.y,b.z),Vector3(a.x,a.y,b.z),col,Vector3.LEFT)
	_quad(st,Vector3(b.x,a.y,a.z),Vector3(b.x,a.y,b.z),Vector3(b.x,b.y,b.z),Vector3(b.x,b.y,a.z),col,Vector3.RIGHT)
	_quad(st,Vector3(a.x,a.y,a.z),Vector3(b.x,a.y,a.z),Vector3(b.x,b.y,a.z),Vector3(a.x,b.y,a.z),col,Vector3.FORWARD)
	_quad(st,Vector3(a.x,a.y,b.z),Vector3(a.x,b.y,b.z),Vector3(b.x,b.y,b.z),Vector3(b.x,a.y,b.z),col,Vector3.BACK)

func build(data: Data,cx: int,cz: int) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	# Four exact global samples per chunk; shared edges have identical colours.
	var x0 := cx*Data.SIZE
	var z0 := cz*Data.SIZE
	var paint00 := data.geography.field(x0,z0,96,"palette_area")
	var paint10 := data.geography.field(x0+Data.SIZE,z0,96,"palette_area")
	var paint01 := data.geography.field(x0,z0+Data.SIZE,96,"palette_area")
	var paint11 := data.geography.field(x0+Data.SIZE,z0+Data.SIZE,96,"palette_area")
	var cells: Dictionary = {}
	var heights := PackedInt32Array()
	heights.resize(18*18)
	for z in range(-1,Data.SIZE+1):
		for x in range(-1,Data.SIZE+1):
			cells[Vector2i(x,z)] = data.column(cx*Data.SIZE+x,cz*Data.SIZE+z)
			heights[(z+1)*18+x+1] = int(cells[Vector2i(x,z)]["height"])
	for z in range(Data.SIZE):
		for x in range(Data.SIZE):
			var p := Vector2i(x,z)
			var sample: Dictionary = cells[p]
			var h: float = float(sample["height"])
			var tone := lerpf(lerpf(paint00,paint10,float(x)/Data.SIZE),lerpf(paint01,paint11,float(x)/Data.SIZE),float(z)/Data.SIZE)
			var col: Color = data.painted_color(sample,tone)
			var a := Vector3(x,h,z)
			_quad(st,a,a+Vector3.RIGHT,a+Vector3(1,0,1),a+Vector3.BACK,col,Vector3.UP,_top_ao_grid(heights,x,z,int(h)),_surface_material(str(sample["biome"])))
			for d: Vector2i in [Vector2i.LEFT,Vector2i.RIGHT,Vector2i.UP,Vector2i.DOWN]:
				var low: float = float(cells[p+d]["height"])
				if low >= h: continue
				var lo := Vector3(x,low,z)
				var hi := a
				var edge := Vector3.BACK
				if d.x == 1:
					lo += Vector3.RIGHT
					hi += Vector3.RIGHT
				elif d.y != 0:
					edge = Vector3.RIGHT
					if d.y == 1:
						lo += Vector3.BACK
						hi += Vector3.BACK
				var face := 0 if d.x == 1 else 1 if d.x == -1 else 4 if d.y == 1 else 5
				_quad(st,lo,hi,hi+edge,lo+edge,data.side_color(sample),Vector3(d.x,0,d.y),_side_ao(cells,x,z,int(low),int(h),face),10 if sample["biome"] in ["desert","coast"] else 11 if sample["biome"] in ["mountains","snowy_highlands","tundra"] else 9)
			if h < Data.SEA:
				var water := Vector3(x,Data.SEA,z)
				_quad(st,water,water+Vector3.RIGHT,water+Vector3(1,0,1),water+Vector3.BACK,Color("#326d98"),Vector3.UP,[],14)
			var tree: int = data.tree_at(cx*Data.SIZE+x,cz*Data.SIZE+z,sample)
			if tree > 0:
				_box(st,a+Vector3(0.32,0,0.32),Vector3(0.36,tree,0.36),Color("#775036"))
				var foliage := Color("#315e3e") if sample["biome"] != "snowy_highlands" else Color("#adc7c5")
				_box(st,a+Vector3(-0.6,tree-1,-0.6),Vector3(2.2,1.6,2.2),foliage)
				_box(st,a+Vector3(-0.2,tree+0.6,-0.2),Vector3(1.4,1.1,1.4),foliage.lightened(0.07))
	return st.commit()
