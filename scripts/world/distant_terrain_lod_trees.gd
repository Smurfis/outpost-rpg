extends RefCounted
## Pure geometry append; no resources, collisions, scene nodes or random state.
const DATA = preload("res://scripts/world/expansion_terrain_data.gd")
const ECOLOGY = preload("res://scripts/world/continental_ecology_plan.gd")
const TERRAIN = preload("res://scripts/world/distant_terrain_lod_mesh.gd")
const MAX_TREES := 8
const MAX_TREE_TRIANGLES := 30 # Three five-face boxes, no invisible undersides.
const MAX_GROUND_ERROR := 2.0

## Evaluate the actual rendered heightfield, rather than trusting a fine
## ground sample which can be above or below the coarse triangle surface.
static func height_at(vertices: PackedVector3Array, at: Vector2) -> float:
	for i in range(0, vertices.size(), 3):
		var a := vertices[i]
		var b := vertices[i+1]
		var c := vertices[i+2]
		var ab := Vector2(b.x-a.x,b.z-a.z)
		var ac := Vector2(c.x-a.x,c.z-a.z)
		var ap := at-Vector2(a.x,a.z)
		var det := ab.cross(ac)
		if is_zero_approx(det): continue
		var u := ap.cross(ac)/det
		var v := ab.cross(ap)/det
		if u >= -0.00001 and v >= -0.00001 and u+v <= 1.00001:
			return a.y+u*(b.y-a.y)+v*(c.y-a.y)
	return NAN

static func select(source: DATA, cell: Vector2i, terrain_vertices: PackedVector3Array) -> Array[Dictionary]:
	var candidates: Array[Dictionary] = []
	if source == null or source.profile != DATA.OUTPOST_PROFILE: return candidates
	for candidate: Dictionary in ECOLOGY.plan(source,cell.x,cell.y):
		if candidate.kind != "wood": continue
		var at: Vector3 = candidate.position
		var local := Vector2(at.x-cell.x*TERRAIN.TILE,at.z-cell.y*TERRAIN.TILE)
		var height := height_at(terrain_vertices,local)
		# Never float, submerge or move a tree a whole cliff down just to
		# match a low-resolution surface. Preserve the natural ID and X/Z.
		if not is_finite(height) or height <= TERRAIN.SEA+1.0 or absf(height-at.y)>MAX_GROUND_ERROR: continue
		candidates.append({"id":candidate.id,"position":Vector3(local.x,height,local.y),"species":candidate.species,"size":candidate.size,"rank":str(candidate.id).sha256_text()})
	# A stable hash ordering avoids always choosing the northern trees.
	candidates.sort_custom(func(a: Dictionary,b: Dictionary)->bool: return str(a.rank)<str(b.rank))
	if candidates.size()>MAX_TREES: candidates.resize(MAX_TREES)
	return candidates

## Emit a clockwise outward quad with the provided axis normal.
static func _quad(vertices: PackedVector3Array,normals: PackedVector3Array,colors: PackedColorArray,a: Vector3,b: Vector3,c: Vector3,d: Vector3,normal: Vector3,color: Color) -> void:
	# Packed arrays are passed by reference in GDScript.
	for p: Vector3 in [a,b,c,a,c,d]:
		vertices.append(p)
		normals.append(normal)
		colors.append(color)

static func _box(vertices: PackedVector3Array,normals: PackedVector3Array,colors: PackedColorArray,center: Vector3,extent: Vector3,color: Color) -> void:
	var lo := center-extent*0.5
	var hi := center+extent*0.5
	var a := Vector3(lo.x,lo.y,lo.z)
	var b := Vector3(hi.x,lo.y,lo.z)
	var c := Vector3(hi.x,lo.y,hi.z)
	var d := Vector3(lo.x,lo.y,hi.z)
	var e := Vector3(lo.x,hi.y,lo.z)
	var f := Vector3(hi.x,hi.y,lo.z)
	var g := Vector3(hi.x,hi.y,hi.z)
	var h := Vector3(lo.x,hi.y,hi.z)
	_quad(vertices,normals,colors,e,f,g,h,Vector3.UP,color.lightened(0.08))
	_quad(vertices,normals,colors,a,b,f,e,Vector3.FORWARD,color)
	_quad(vertices,normals,colors,b,c,g,f,Vector3.RIGHT,color.darkened(0.09))
	_quad(vertices,normals,colors,c,d,h,g,Vector3.BACK,color.darkened(0.14))
	_quad(vertices,normals,colors,d,a,e,h,Vector3.LEFT,color)

## Append to the existing terrain surface (no extra material or draw surface).
## Return a count for telemetry; the original arrays contain the terrain first.
static func append_trees(source: DATA,cell: Vector2i,arrays: Array, hidden_ids: PackedStringArray = PackedStringArray()) -> int:
	if arrays.is_empty(): return 0
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var colors: PackedColorArray = arrays[Mesh.ARRAY_COLOR]
	var trees := select(source,cell,vertices)
	var emitted := 0
	for tree: Dictionary in trees:
		# Filter after ranking/capping: harvesting must not promote another tree.
		if hidden_ids.has(str(tree.id)): continue
		emitted += 1
		var at: Vector3 = tree.position
		var s := float(tree.size)
		var species := int(tree.species)
		var leaf := Color("#527b45")
		match species:
			1: leaf = Color("#6b914a")
			2: leaf = Color("#758c48")
			3: leaf = Color("#365b49")
			4: leaf = Color("#466c52")
		_box(vertices,normals,colors,at+Vector3.UP*0.55*s,Vector3(0.28,1.1,0.28)*s,Color("#78583d"))
		if species == 3:
			_box(vertices,normals,colors,at+Vector3.UP*1.40*s,Vector3(1.35,0.85,1.35)*s,leaf)
			_box(vertices,normals,colors,at+Vector3.UP*2.04*s,Vector3(0.78,0.65,0.78)*s,leaf.lightened(0.08))
		else:
			_box(vertices,normals,colors,at+Vector3.UP*1.45*s,Vector3(1.5,1.05,1.5)*s,leaf)
			_box(vertices,normals,colors,at+Vector3.UP*2.04*s,Vector3(0.95,0.55,0.95)*s,leaf.lightened(0.05))
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = colors
	return emitted
