extends RefCounted
## Visual-only stepped mainland LOD. Uses the existing source, palette and
## tile ownership rules; never generates occupancy or gameplay collision.
const DATA=preload("res://scripts/world/expansion_terrain_data.gd")
const OLD=preload("res://scripts/world/distant_terrain_lod_mesh.gd")
const TILE:=OLD.TILE
const STRIDE:=OLD.FINE
const SIDES: Array[Vector2i]=[Vector2i.UP,Vector2i.RIGHT,Vector2i.DOWN,Vector2i.LEFT]
const MAX_TRIANGLES:=112 # 16 top quads + at most 40 exposed wall quads

static func _sample(source:DATA,origin:Vector2i,at:Vector2i,step:int,cache:Dictionary)->Dictionary:
	# Both resolutions share the exact four-unit boundary lattice.
	# Coarse interiors share one eight-unit plateau but keep aligned edges.
	var center:=at+Vector2i(2,2)
	if step==OLD.COARSE and at.x in [4,8] and at.y in [4,8]:
		center=Vector2i(8,8)
	var world:=origin+center
	if cache.has(world): return cache[world]
	var column:=source.column(world.x,world.y)
	var raw_height:=float(column.height)
	var h:=maxf(raw_height,OLD.SEA)
	var color:=source.color_at(column) if raw_height>=OLD.SEA else OLD.water_color(h,raw_height)
	var result:Dictionary={"height":h,"color":color}
	cache[world]=result
	return result

static func _quad(vertices:PackedVector3Array,normals:PackedVector3Array,colors:PackedColorArray,a:Vector3,b:Vector3,c:Vector3,d:Vector3,normal:Vector3,color:Color)->void:
	for p:Vector3 in [a,b,c,a,c,d]:
		vertices.append(p)
		normals.append(normal)
		colors.append(color)

static func _wall(vertices:PackedVector3Array,normals:PackedVector3Array,colors:PackedColorArray,at:Vector2i,side:int,high:float,low:float,color:Color,inset:float=0.0)->void:
	if high-low<=0.0001: return
	var x:=float(at.x)
	var z:=float(at.y)
	var w:=float(STRIDE)
	var a:=Vector3(x,high,z)
	var b:=Vector3(x+w,high,z)
	match side:
		1:
			a=Vector3(x+w,high,z)
			b=Vector3(x+w,high,z+w)
		2:
			a=Vector3(x+w,high,z+w)
			b=Vector3(x,high,z+w)
		3:
			a=Vector3(x,high,z+w)
			b=Vector3(x,high,z)
	var normal:=Vector3(SIDES[side].x,0,SIDES[side].y)
	# A curtain at a physical seam is inset into the proxy by a tiny
	# amount, so it cannot occupy the same plane as a native cliff face.
	a-=normal*inset
	b-=normal*inset
	var c:=Vector3(b.x,low,b.z)
	var d:=Vector3(a.x,low,a.z)
	_quad(vertices,normals,colors,a,d,c,b,normal,color)

## CODEX REVIEW: replace the fixed four-block silhouette lattice with a
## greedy plateau mesher if profiling warrants it. Keep boundary samples
## shared across fine/coarse tiles and all faces axis-aligned.
## proxy_edges only names neighbouring desired visual-only columns;
## physical_edges only names confirmed natural physical neighbours.
## Never emit both kinds of wall at the same edge.
static func build(source:DATA,cell:Vector2i,step:int,proxy_edges:int=15,physical_edges:int=0)->Array:
	if source==null or step not in [OLD.FINE,OLD.COARSE]: return []
	var origin:=cell*TILE
	var cache:Dictionary={}
	var vertices:=PackedVector3Array()
	var normals:=PackedVector3Array()
	var colors:=PackedColorArray()
	for z in range(0,TILE,STRIDE):
		for x in range(0,TILE,STRIDE):
			var at:=Vector2i(x,z)
			var sample:=_sample(source,origin,at,step,cache)
			var h:float=sample.height
			var color:Color=sample.color
			_quad(vertices,normals,colors,Vector3(x,h,z),Vector3(x+STRIDE,h,z),Vector3(x+STRIDE,h,z+STRIDE),Vector3(x,h,z+STRIDE),Vector3.UP,color)
			for side in range(4):
				var adjacent:=at+SIDES[side]*STRIDE
				var interior:=adjacent.x>=0 and adjacent.y>=0 and adjacent.x<TILE and adjacent.y<TILE
				var low:float=h
				var inset:=0.0
				if interior or (proxy_edges & (1<<side))!=0:
					# Across a tile boundary the adjacent cell always uses
					# fine sampling, regardless of the neighbour's LOD.
					var other:=_sample(source,origin,adjacent,step if interior else OLD.FINE,cache)
					low=float(other.height)
				elif (physical_edges & (1<<side))!=0:
					# Natural physical neighbour has full-resolution heights.
					# Only cover exposed gap below our top, never overlap its
					# horizontal footprint. Unknown/edited neighbours skip.
					for offset in range(STRIDE):
						var edge:=origin+at
						match side:
							0: edge+=Vector2i(offset,-1)
							1: edge+=Vector2i(STRIDE,offset)
							2: edge+=Vector2i(offset,STRIDE)
							3: edge+=Vector2i(-1,offset)
						low=minf(low,maxf(float(source.column(edge.x,edge.y).height),OLD.SEA))
					inset=0.02
				_wall(vertices,normals,colors,at,side,h,low,color.darkened(0.16),inset)
	var arrays:Array=[]
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX]=vertices
	arrays[Mesh.ARRAY_NORMAL]=normals
	arrays[Mesh.ARRAY_COLOR]=colors
	return arrays
