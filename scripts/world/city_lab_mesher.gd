extends RefCounted
## Greedy meshing per 16-cube section. Occupancy queries cross section boundaries.
const SECTION := 16
const LIGHTING = preload("res://scripts/world/voxel_face_lighting.gd")
const NORMALS: Array[Vector3i] = [Vector3i.RIGHT,Vector3i.LEFT,Vector3i.UP,Vector3i.DOWN,Vector3i.BACK,Vector3i.FORWARD]
const PALETTE: Array[Color] = [Color("#71855c"),Color("#a99b82"),Color("#777d83"),Color("#4d5158"),Color("#997452"),Color("#4c754c"),Color("#8e3c3e")]

var palette: Array[Color] = PALETTE.duplicate()
var terrain_profiles := false

func set_architecture(style: String) -> void:
	palette = PALETTE.duplicate()
	terrain_profiles = style == "terrain"
	match style:
		"terrain":
			palette.assign([Color("#739b50"),Color("#806347"),Color("#85878a"),Color("#d3bc82"),Color("#e0e8ec"),Color("#416d3f"),Color("#896342")])
		"goblin":
			palette.assign([Color("#667451"),Color("#9b8866"),Color("#77796b"),Color("#494139"),Color("#896343"),Color("#526a43"),Color("#863d31")])
		"skeletal":
			palette.assign([Color("#66655d"),Color("#a39a84"),Color("#929087"),Color("#43454a"),Color("#c0b29b"),Color("#596a63"),Color("#62617e")])
		"woodland":
			palette[2] = Color("#896b48")
			palette[3] = Color("#554736")
			palette[5] = Color("#345d39")
		"sandstone":
			palette[0] = Color("#d3b87e")
			palette[1] = Color("#bf9a66")
			palette[2] = Color("#deb47e")
			palette[3] = Color("#a77a50")
		"northern":
			palette[0] = Color("#d4dedf")
			palette[2] = Color("#83939b")
		"dwarven":
			palette[0] = Color("#777573")
			palette[1] = Color("#8a8175")
			palette[2] = Color("#686e76")
			palette[3] = Color("#424953")
			palette[6] = Color("#c29343")
			palette[4] = Color("#ad9270")
			palette[5] = Color("#53676b")
		"coastal":
			palette[0] = Color("#b4ab7a")
			palette[4] = Color("#aa8968")

func section_of(p: Vector3i) -> Vector3i:
	# Local bounded coordinates only; floor division handles negative Y.
	return Vector3i(floori(p.x/16.0),floori(p.y/16.0),floori(p.z/16.0))

func bucket(blocks: Dictionary) -> Dictionary:
	var sections: Dictionary = {}
	for p: Vector3i in blocks:
		var key := section_of(p)
		if not sections.has(key): sections[key] = []
		sections[key].append(p)
	return sections

func _plane(p: Vector3i, face: int) -> int:
	if face < 2: return p.x
	if face < 4: return p.y
	return p.z

func _uv(p: Vector3i, face: int) -> Vector2i:
	if face < 2: return Vector2i(p.z,p.y)
	if face < 4: return Vector2i(p.x,p.z)
	return Vector2i(p.x,p.y)

func _point(face: int, plane: int, u: int, v: int) -> Vector3:
	var f := plane+1 if face%2 == 0 else plane
	if face < 2: return Vector3(f,v,u)
	if face < 4: return Vector3(u,f,v)
	return Vector3(u,v,f)

func rectangles(blocks: Dictionary, cells: Array, key: Vector3i) -> Dictionary:
	var origin := key*SECTION
	var masks: Dictionary = {}
	var exposed := 0
	for p: Vector3i in cells:
		var local := p-origin
		for face in range(6):
			if blocks.has(p+NORMALS[face]): continue
			var group := Vector3i(face,_plane(local,face),int(blocks[p]))
			if not masks.has(group): masks[group] = {}
			masks[group][_uv(local,face)] = LIGHTING.signature(blocks,p,face)
			exposed += 1
	var quads: Array = []
	for group: Vector3i in masks:
		var mask: Dictionary = masks[group]
		for v in range(SECTION):
			for u in range(SECTION):
				if not mask.has(Vector2i(u,v)): continue
				var lighting: int = mask[Vector2i(u,v)]
				var w := 1
				while u+w < SECTION and mask.get(Vector2i(u+w,v),-1) == lighting: w += 1
				var h := 1
				while v+h < SECTION:
					var full := true
					for x in range(u,u+w):
						if mask.get(Vector2i(x,v+h),-1) != lighting:
							full = false
							break
					if not full: break
					h += 1
				for y in range(v,v+h):
					for x in range(u,u+w): mask.erase(Vector2i(x,y))
				quads.append([group,u,v,w,h,lighting])
	return {"quads":quads,"exposed":exposed}

func build_mesh(result: Dictionary, indexed: bool = true) -> ArrayMesh:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var vertex_base := 0
	for quad in result["quads"]:
		var group: Vector3i = quad[0]
		var u: int = quad[1]
		var v: int = quad[2]
		var w: int = quad[3]
		var h: int = quad[4]
		var lighting: int = quad[5] if quad.size() > 5 else 255
		var points: Array[Vector3] = [
			_point(group.x,group.y,u,v),_point(group.x,group.y,u+w,v),
			_point(group.x,group.y,u+w,v+h),_point(group.x,group.y,u,v+h)]
		var normal := Vector3(NORMALS[group.x])
		# Godot uses clockwise front faces.
		var diagonal_flip: bool = LIGHTING.unpack(lighting,0)+LIGHTING.unpack(lighting,2) > LIGHTING.unpack(lighting,1)+LIGHTING.unpack(lighting,3)
		var order := [0,1,2,0,2,3] if not diagonal_flip else [0,1,3,1,2,3]
		if (points[1]-points[0]).cross(points[2]-points[0]).dot(normal)>0:
			order = [0,2,1,0,3,2] if not diagonal_flip else [0,3,1,1,3,2]
		# Four independent corners per quad preserve UV seams and flat normals.
		# Retain the legacy path for exact A/B verification.
		var corners := [0,1,2,3] if indexed else order
		for index in corners:
			surface.set_normal(normal)
			var vertex_color: Color = palette[group.z]
			vertex_color.a = float(LIGHTING.unpack(lighting,index))/3.0
			surface.set_color(vertex_color)
			surface.set_uv([Vector2.ZERO,Vector2.RIGHT,Vector2.ONE,Vector2.DOWN][index])
			var profile: int = [8,9,11,10,12,13,15][group.z] if terrain_profiles else group.z
			surface.set_uv2(Vector2(float(profile),0.0))
			surface.add_vertex(points[index])
		if indexed:
			for index in order:
				surface.add_index(vertex_base + int(index))
			vertex_base += 4
	return surface.commit()

## Pure CPU arrays: safe for a private mesher on the worker. No SurfaceTool,
## ArrayMesh, scene tree or GPU resources are touched here.
func packed_arrays(result: Dictionary) -> Array:
	var quads: Array=result.quads
	if quads.is_empty(): return []
	var vertices:=PackedVector3Array()
	var normals:=PackedVector3Array()
	var colors:=PackedColorArray()
	var uv:=PackedVector2Array()
	var uv2:=PackedVector2Array()
	var indices:=PackedInt32Array()
	var count:=quads.size()*4
	vertices.resize(count)
	normals.resize(count)
	colors.resize(count)
	uv.resize(count)
	uv2.resize(count)
	indices.resize(quads.size()*6)
	var base:=0
	var write:=0
	for quad in quads:
		var group: Vector3i=quad[0]
		var u: int=quad[1]
		var v: int=quad[2]
		var w: int=quad[3]
		var h: int=quad[4]
		var lighting: int=quad[5] if quad.size()>5 else 255
		var points: Array[Vector3]=[_point(group.x,group.y,u,v),_point(group.x,group.y,u+w,v),_point(group.x,group.y,u+w,v+h),_point(group.x,group.y,u,v+h)]
		var normal:=Vector3(NORMALS[group.x])
		var flip: bool=LIGHTING.unpack(lighting,0)+LIGHTING.unpack(lighting,2)>LIGHTING.unpack(lighting,1)+LIGHTING.unpack(lighting,3)
		var order: Array=[0,1,2,0,2,3] if not flip else [0,1,3,1,2,3]
		if (points[1]-points[0]).cross(points[2]-points[0]).dot(normal)>0:
			order=[0,2,1,0,3,2] if not flip else [0,3,1,1,3,2]
		var profile: int=[8,9,11,10,12,13,15][group.z] if terrain_profiles else group.z
		for i in 4:
			var color: Color=palette[group.z]
			color.a=float(LIGHTING.unpack(lighting,i))/3.0
			vertices[base+i]=points[i]
			normals[base+i]=normal
			colors[base+i]=color
			uv[base+i]=[Vector2.ZERO,Vector2.RIGHT,Vector2.ONE,Vector2.DOWN][i]
			uv2[base+i]=Vector2(float(profile),0.0)
		for i: int in order:
			indices[write]=base+i
			write+=1
		base+=4
	var arrays: Array=[]
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX]=vertices
	arrays[Mesh.ARRAY_NORMAL]=normals
	arrays[Mesh.ARRAY_COLOR]=colors
	arrays[Mesh.ARRAY_TEX_UV]=uv
	arrays[Mesh.ARRAY_TEX_UV2]=uv2
	arrays[Mesh.ARRAY_INDEX]=indices
	return arrays
