extends RefCounted
## Preserve original per-cell atlas tiles independently of physical materials.
const MESHER = preload("res://scripts/world/voxel_section_mesher.gd")
const STORE = preload("res://scripts/world/voxel_section_store.gd")
const CITY = preload("res://scripts/world/city_lab_mesher.gd")
const EDIT_TILES := [0, 0, 3, 4, 16, 1, 9, 11]

static func build(data: Dictionary) -> ArrayMesh:
	var tiles: PackedInt32Array = data.island_top_tiles
	var heights: PackedInt32Array = data.island_heights
	if tiles.size() != 256 or heights.size() != 256: return null
	var edits: Dictionary = data.island_edits
	var section: Array = data.section
	var origin := Vector3(section[0] * 16,section[1] * 16,section[2] * 16)
	var rows: Array = MESHER.unpack_quads(data.quads) if data.quads is PackedInt32Array else data.quads
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var mesher := CITY.new()
	for quad in rows:
		var group: Vector3i = quad[0]
		var face := group.x
		for v in range(int(quad[2]),int(quad[2])+int(quad[4])):
			var u := int(quad[1])
			var end := u + int(quad[3])
			while u < end:
				var tile := _tile(face, group.y, u, v, origin, tiles, heights, edits)
				var next := u + 1
				# Horizontal runs share world UVs and the same vertical fringe
				# height. Never merge different original atlas tiles.
				while next < end and _tile(face, group.y, next, v, origin, tiles, heights, edits) == tile:
					next += 1
				var a:Vector3 = mesher._point(face,group.y,u,v)
				var b:Vector3 = mesher._point(face,group.y,next,v)
				var c:Vector3 = mesher._point(face,group.y,next,v+1)
				var d:Vector3 = mesher._point(face,group.y,u,v+1)
				if (b-a).cross(c-a).dot(Vector3(MESHER.NORMALS[face]))>0:
					var swap:=b
					b=d
					d=swap
				var axes := "x" if face<2 else "top" if face<4 else "z"
				_emit(surface,a,b,c,d,origin,tile,axes,Vector3(MESHER.NORMALS[face]))
				u = next
	return surface.commit()

static func _tile(face: int, plane: int, u: int, v: int, origin: Vector3, tiles: PackedInt32Array, heights: PackedInt32Array, edits: Dictionary) -> int:
	var cell := MESHER._local(face, plane, u, v)
	var index := STORE.local_index(cell)
	if edits.has(index):
		var material := int(edits[index])
		if material > 0 and material < EDIT_TILES.size(): return EDIT_TILES[material]
	elif face == 2 and int(origin.y) + cell.y == heights[cell.z * 16 + cell.x] - 1:
		return tiles[cell.z * 16 + cell.x]
	return 4

static func _emit(surface:SurfaceTool,a:Vector3,b:Vector3,c:Vector3,d:Vector3,origin:Vector3,tile:int,axes:String,normal:Vector3) -> void:
	for point:Vector3 in [a,b,c,a,c,d]:
		var world := point+origin
		var uv := Vector2(world.x,world.z) if axes=="top" else Vector2(world.z,world.y) if axes=="x" else Vector2(world.x,world.y)
		surface.set_normal(normal)
		surface.set_uv(uv)
		surface.set_uv2(Vector2(tile,-9999.0 if axes=="top" else maxf(maxf(a.y,b.y),maxf(c.y,d.y))+origin.y))
		surface.add_vertex(point)
