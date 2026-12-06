extends RefCounted
## Main-thread, off-tree mixed-section resource adapter. Never publishes
## or changes the physical store. The regular full-cube path is unchanged.
const SHAPES=preload("res://scripts/world/gardening_section_candidate.gd")
const MESHER=preload("res://scripts/world/voxel_section_mesher.gd")
const CITY=preload("res://scripts/world/city_lab_mesher.gd")
const ISLAND=preload("res://scripts/world/island_atlas_mesh.gd")
const ATLAS=preload("res://scripts/voxel/greedy_mesher.gd")

static func build(data:Dictionary,terrain_material:Material,architecture:String)->Dictionary:
	if data.get("mode","")!="mixed" or data.get("architecture",architecture)!=architecture or not data.get("section") is Array or data.section.size()!=3 or not data.get("faces") is Array or not data.get("triangles") is PackedVector3Array: return {}
	for value:Variant in data.section:
		if not value is int: return {}
	var faces:Array=data.faces
	var triangles:PackedVector3Array=data.triangles
	if faces.size()>16*16*16*6 or triangles.size()!=faces.size()*6: return {}
	var island:bool=data.has("island_top_tiles")
	var tiles:PackedInt32Array
	var heights:PackedInt32Array
	var edits:Dictionary={}
	if island:
		if not data.island_top_tiles is PackedInt32Array or not data.get("island_heights") is PackedInt32Array or not data.get("island_edits") is Dictionary: return {}
		tiles=data.island_top_tiles
		heights=data.island_heights
		edits=data.island_edits
		if tiles.size()!=256 or heights.size()!=256: return {}
	var origin:=Vector3(data.section[0]*16,data.section[1]*16,data.section[2]*16)
	# Existing mainland gradient can round local vertices when compression
	# is on. Never round mixed heights. Snapshot the material for this
	# candidate only; live uniform synchronization is a later owner task.
	var mainland:Material=terrain_material
	if not island:
		if mainland==null: return {}
		if mainland is ShaderMaterial and mainland.get_shader_parameter("section_grid_snap")==true:
			mainland=mainland.duplicate()
			mainland.set_shader_parameter("section_grid_snap",false)
	var palette:=CITY.new()
	palette.set_architecture(architecture)
	var surfaces:Array[SurfaceTool]=[SurfaceTool.new(),SurfaceTool.new()]
	for st:SurfaceTool in surfaces: st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var used:Array[bool]=[false,false]
	var seen:Dictionary={}
	for i:int in range(faces.size()):
		var row:Variant=faces[i]
		if not row is Dictionary or not row.get("cell") is Vector3i: return {}
		for field:String in ["face","material","shape","low","high"]:
			if not row.get(field) is int: return {}
		var cell:Vector3i=row.cell
		var face:int=row.face
		var id:int=row.material
		var kind:int=row.shape
		var lo:int=row.low
		var hi:int=row.high
		if mini(cell.x,mini(cell.y,cell.z))<0 or maxi(cell.x,maxi(cell.y,cell.z))>=16 or face<0 or face>5 or id<1 or id>7 or kind<0 or kind>3: return {}
		var height:int=10 if kind==SHAPES.FULL else 9
		if (face==2 and (lo!=height or hi!=height)) or (face==3 and (lo!=0 or hi!=0)) or (face!=2 and face!=3 and (hi!=height or lo<0 or lo>=hi or lo not in [0,9])): return {}
		var key:=Vector4i(cell.x,cell.y,cell.z,face)
		if seen.has(key): return {}
		seen[key]=true
		var expected:=SHAPES._face(cell,face,lo,hi)
		for j:int in range(6):
			if triangles[i*6+j]!=expected[j]: return {}
		var atlas:bool=island or kind!=SHAPES.FULL
		var slot:int=1 if atlas else 0
		var st:SurfaceTool=surfaces[slot]
		var tile:int=3
		if kind==SHAPES.PATH: tile=5 if face==2 else 3
		elif kind==SHAPES.SOIL_DRY: tile=ATLAS.TILE_HOED_SOIL if face==2 else 3
		elif kind==SHAPES.SOIL_MOIST: tile=ATLAS.TILE_MOIST_SOIL if face==2 else 3
		elif island:
			var plane:int=palette._plane(cell,face)
			var uv_cell:=palette._uv(cell,face)
			tile=ISLAND._tile(face,plane,uv_cell.x,uv_cell.y,origin,tiles,heights,edits)
		var normal:=Vector3(MESHER.NORMALS[face])
		for point:Vector3 in expected:
			var uv_point:=point+origin if atlas else point-Vector3(cell)
			var uv:=Vector2(uv_point.z,uv_point.y) if face<2 else Vector2(uv_point.x,uv_point.z) if face<4 else Vector2(uv_point.x,uv_point.y)
			st.set_normal(normal)
			st.set_uv(uv)
			if atlas:
				st.set_color(Color.WHITE)
				st.set_uv2(Vector2(tile,-9999.0 if face<4 else float(cell.y)+float(hi)/10.0+origin.y))
				if face<2: st.set_uv2(Vector2(tile,float(cell.y)+float(hi)/10.0+origin.y))
			else:
				st.set_color(palette.palette[id-1])
				var profile:int=[8,9,11,10,12,13,15][id-1] if palette.terrain_profiles else id-1
				st.set_uv2(Vector2(profile,0))
			st.add_vertex(point)
		used[slot]=true
	var mesh:=ArrayMesh.new()
	for i:int in range(2):
		if not used[i]: continue
		surfaces[i].set_material(ATLAS.material() if i==1 else mainland)
		surfaces[i].commit(mesh)
	# Collision is generated from the same emitted visible triangles;
	# never use the integer-cube native validator on this candidate.
	if faces.is_empty(): return {"mesh":null,"collision":null,"native":false}
	var actual:=mesh.get_faces()
	if actual.size()!=triangles.size(): return {}
	var collision:=ConcavePolygonShape3D.new()
	collision.set_faces(actual)
	return {"mesh":mesh,"collision":collision,"native":false}
