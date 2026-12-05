extends RefCounted
## Visual-only 2x2 LOD grouping; originals remain available for immediate fallback.
const WIDTH := 2
const TILE := 16
# CODEX REVIEW: four stepped tiles, up to 112 terrain/curtain triangles
# plus eight 30-triangle trees per tile. Still a strict bounded batch.
const MAX_VERTICES := 4*(112+8*30)*3

static func region_of(cell: Vector2i) -> Vector2i:
	return Vector2i(cell.x>>1,cell.y>>1)

static func combine(region: Vector2i,sources: Dictionary) -> Array:
	if sources.size()<2 or sources.size()>4: return []
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var colors := PackedColorArray()
	var cells := sources.keys()
	cells.sort()
	for cell: Vector2i in cells:
		if region_of(cell)!=region: return []
		var arrays: Array = sources[cell]
		if arrays.size()!=Mesh.ARRAY_MAX: return []
		for channel in Mesh.ARRAY_MAX:
			if channel not in [Mesh.ARRAY_VERTEX,Mesh.ARRAY_NORMAL,Mesh.ARRAY_COLOR] and arrays[channel]!=null: return []
		var v: PackedVector3Array=arrays[Mesh.ARRAY_VERTEX]
		var n: PackedVector3Array=arrays[Mesh.ARRAY_NORMAL]
		var c: PackedColorArray=arrays[Mesh.ARRAY_COLOR]
		if v.is_empty() or v.size()%3!=0 or v.size()!=n.size() or v.size()!=c.size() or vertices.size()+v.size()>MAX_VERTICES: return []
		var offset := cell-region*WIDTH
		var shift := Vector3(offset.x*TILE,0,offset.y*TILE)
		for point in v: vertices.append(point+shift)
		normals.append_array(n)
		colors.append_array(c)
	var out: Array=[]
	out.resize(Mesh.ARRAY_MAX)
	out[Mesh.ARRAY_VERTEX]=vertices
	out[Mesh.ARRAY_NORMAL]=normals
	out[Mesh.ARRAY_COLOR]=colors
	return out
