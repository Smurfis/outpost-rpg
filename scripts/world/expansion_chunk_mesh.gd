extends RefCounted
## Chunk-local surface mesh. Samples a one-column halo for cliff faces.
const Data = preload("res://scripts/world/expansion_terrain_data.gd")

func _quad(st: SurfaceTool,a: Vector3,b: Vector3,c: Vector3,d: Vector3,col: Color,normal: Vector3) -> void:
	for v in [a,b,c,a,c,d]:
		st.set_color(col)
		st.set_normal(normal)
		st.add_vertex(v)

func _box(st: SurfaceTool,p: Vector3,s: Vector3,col: Color) -> void:
	var a := p
	var b := p+s
	_quad(st,Vector3(a.x,b.y,a.z),Vector3(b.x,b.y,a.z),Vector3(b.x,b.y,b.z),Vector3(a.x,b.y,b.z),col,Vector3.UP)
	_quad(st,Vector3(a.x,a.y,a.z),Vector3(a.x,b.y,a.z),Vector3(a.x,b.y,b.z),Vector3(a.x,a.y,b.z),col,Vector3.LEFT)
	_quad(st,Vector3(b.x,a.y,a.z),Vector3(b.x,a.y,b.z),Vector3(b.x,b.y,b.z),Vector3(b.x,b.y,a.z),col,Vector3.RIGHT)
	_quad(st,Vector3(a.x,a.y,a.z),Vector3(b.x,a.y,a.z),Vector3(b.x,b.y,a.z),Vector3(a.x,b.y,a.z),col,Vector3.FORWARD)
	_quad(st,Vector3(a.x,a.y,b.z),Vector3(a.x,b.y,b.z),Vector3(b.x,b.y,b.z),Vector3(b.x,a.y,b.z),col,Vector3.BACK)

func build(data: RefCounted,cx: int,cz: int) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var cells: Dictionary = {}
	for z in range(-1,Data.SIZE+1):
		for x in range(-1,Data.SIZE+1):
			cells[Vector2i(x,z)] = data.column(cx*Data.SIZE+x,cz*Data.SIZE+z)
	for z in range(Data.SIZE):
		for x in range(Data.SIZE):
			var p := Vector2i(x,z)
			var sample: Dictionary = cells[p]
			var h: float = float(sample["height"])
			var col: Color = data.color_at(sample)
			var a := Vector3(x,h,z)
			_quad(st,a,a+Vector3.RIGHT,a+Vector3(1,0,1),a+Vector3.BACK,col,Vector3.UP)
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
				_quad(st,lo,hi,hi+edge,lo+edge,col.darkened(0.22),Vector3(d.x,0,d.y))
			if h < Data.SEA:
				var water := Vector3(x,Data.SEA,z)
				_quad(st,water,water+Vector3.RIGHT,water+Vector3(1,0,1),water+Vector3.BACK,Color("#326d98"),Vector3.UP)
			var tree: int = data.tree_at(cx*Data.SIZE+x,cz*Data.SIZE+z,sample)
			if tree > 0:
				_box(st,a+Vector3(0.32,0,0.32),Vector3(0.36,tree,0.36),Color("#775036"))
				var foliage := Color("#315e3e") if sample["biome"] != "snowy_highlands" else Color("#adc7c5")
				_box(st,a+Vector3(-0.6,tree-1,-0.6),Vector3(2.2,1.6,2.2),foliage)
				_box(st,a+Vector3(-0.2,tree+0.6,-0.2),Vector3(1.4,1.1,1.4),foliage.lightened(0.07))
	return st.commit()
