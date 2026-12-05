extends RefCounted
## Shape-aware replacement patch, not an overlay. Both visual mesh and
## physical triangles come from this exact geometry. The live publisher
## must replace the corresponding old full-cube faces atomically.
const PALETTE=preload("res://scripts/voxel/voxel_palette.gd")
const GARDEN_ATLAS="res://assets/voxel/gardening_terrain_16px.svg"
const HEIGHT:=0.9
const SIDES:Array[Vector3i]=[Vector3i.FORWARD,Vector3i.RIGHT,Vector3i.BACK,Vector3i.LEFT]
const KINDS:Array[String]=["air","grass","dirt","stone","wood","sand","snow","leaves","path","soil_dry","soil_moist"]
const MAX_PATCH:=4096
static var garden_material:StandardMaterial3D

static func height(kind:String)->float:
	if kind=="air": return 0.0
	return HEIGHT if kind in ["path","soil_dry","soil_moist"] else 1.0

static func lowered(kind:String)->bool:
	return kind in ["path","soil_dry","soil_moist"]

static func _connected(a:String,b:String)->bool:
	return (a=="path" and b=="path") or (a in ["soil_dry","soil_moist"] and b in ["soil_dry","soil_moist"])

static func _material()->StandardMaterial3D:
	if garden_material!=null: return garden_material
	var texture:=load(GARDEN_ATLAS) as Texture2D
	if texture==null or texture.get_size()!=Vector2(32,32): return null
	garden_material=StandardMaterial3D.new()
	garden_material.albedo_texture=texture
	garden_material.texture_filter=BaseMaterial3D.TEXTURE_FILTER_NEAREST
	garden_material.roughness=1.0
	garden_material.vertex_color_use_as_albedo=true
	return garden_material

static func _garden(kind:String)->bool:
	return kind in ["soil_dry","soil_moist"]

static func _tile(kind:String,top:bool)->int:
	match kind:
		"soil_dry": return 0 if top else 1
		"soil_moist": return 2 if top else 3
		"path": return 5 if top else 3
		"grass": return 0 if top else 3
		"dirt": return 3
		"stone": return 4
		"wood": return 11
		"sand": return 5
		"snow": return 4
		"leaves": return 9
	return 3

static func _sample(cell:Vector3i,patch:Dictionary,sample:Callable)->String:
	return str(patch[cell]) if patch.has(cell) else str(sample.call(cell))

static func _quad(st:SurfaceTool,base:Vector3,uv_origin:Vector3,a:Vector3,b:Vector3,c:Vector3,d:Vector3,normal:Vector3,tile:int,grid:int,tint:Color)->void:
	# Clockwise faces with explicit normals. Use UV subrectangles on
	# segmented tops so furrows do not repeat across every border strip.
	if (c-a).cross(b-a).dot(normal)<0.0:
		var swap:=b
		b=d
		d=swap
	var px:=float(grid*16)
	var tex_base:=Vector2((tile%grid)*16,(tile/grid)*16)+Vector2(0.5,0.5)
	for point:Vector3 in [a,b,c,a,c,d]:
		var p:=point-uv_origin
		var uv:=Vector2(p.x,p.z) if absf(normal.y)>0.5 else Vector2(p.z,1.0-p.y) if absf(normal.x)>0.5 else Vector2(p.x,1.0-p.y)
		st.set_uv((tex_base+uv*15.0)/px)
		st.set_normal(normal)
		st.set_color(tint)
		st.add_vertex(point-base)

## CODEX REVIEW: this deliberately simple, unit-face mesh is a reference
## implementation for mixed full/lowered heights. Merge adjacent equal
## surfaces with the existing greedy mesher after native shape parity.
## Neighbour halo must include every affected adjacent solid. Publishing
## just a lowered cell without rebuilding its higher neighbour would
## omit the exposed 0.1-unit lip.
static func build(patch:Dictionary,sample:Callable,origin:Vector3i=Vector3i.ZERO,make_collision:bool=true)->Dictionary:
	if not sample.is_valid() or patch.is_empty() or patch.size()>MAX_PATCH: return {}
	var surfaces:Array[SurfaceTool]=[SurfaceTool.new(),SurfaceTool.new()]
	for st:SurfaceTool in surfaces: st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var used:=[false,false]
	for cell:Variant in patch:
		if not cell is Vector3i or patch[cell] not in KINDS: return {}
		var p:Vector3i=cell
		var kind:String=patch[cell]
		if kind=="air": continue
		var h:=height(kind)
		var base:=Vector3(p)
		var material_index:=1 if _garden(kind) else 0
		var st:SurfaceTool=surfaces[material_index]
		var grid:=2 if material_index==1 else 4
		var above:=_sample(p+Vector3i.UP,patch,sample)
		var below:=_sample(p+Vector3i.DOWN,patch,sample)
		if above not in KINDS or below not in KINDS: return {}
		if lowered(kind) and above!="air": return {} # must restore before stacking
		var neighbours:Array[String]=[]
		var mask:=0
		for i:int in range(4):
			var neighbour:=_sample(p+SIDES[i],patch,sample)
			if neighbour not in KINDS: return {}
			neighbours.append(neighbour)
			if _connected(kind,neighbour): mask|=1<<i
		if above=="air":
			var top:=float(p.y)+h
			# Connected raised edges are absent; only outside edges receive
			# darker furrow/road borders. No decals or coplanar geometry.
			var cuts:Array[float]=[0.0,0.125,0.875,1.0] if lowered(kind) else [0.0,1.0]
			for z:int in range(cuts.size()-1):
				for x:int in range(cuts.size()-1):
					var border:=lowered(kind) and ((z==0 and (mask&1)==0) or (x==2 and (mask&2)==0) or (z==2 and (mask&4)==0) or (x==0 and (mask&8)==0))
					var tint:=Color(0.88,0.88,0.88) if border else Color.WHITE
					var a:=Vector3(p.x+cuts[x],top,p.z+cuts[z])
					var b:=Vector3(p.x+cuts[x+1],top,p.z+cuts[z])
					var c:=Vector3(p.x+cuts[x+1],top,p.z+cuts[z+1])
					var d:=Vector3(p.x+cuts[x],top,p.z+cuts[z+1])
					_quad(st,Vector3(origin),base,a,b,c,d,Vector3.UP,_tile(kind,true),grid,tint)
					used[material_index]=true
		if height(below)<1.0:
			_quad(st,Vector3(origin),base,base,base+Vector3.RIGHT,base+Vector3(1,0,1),base+Vector3.BACK,Vector3.DOWN,_tile(kind,false),grid,Color.WHITE)
			used[material_index]=true
		for side:int in range(4):
			var low:=height(neighbours[side])
			if low>=h: continue
			var a:=base+Vector3(0,low,0)
			var b:=base+Vector3(1,low,0)
			match side:
				1:
					a=base+Vector3(1,low,0)
					b=base+Vector3(1,low,1)
				2:
					a=base+Vector3(1,low,1)
					b=base+Vector3(0,low,1)
				3:
					a=base+Vector3(0,low,1)
					b=base+Vector3(0,low,0)
			_quad(st,Vector3(origin),base,a,b,b+Vector3.UP*(h-low),a+Vector3.UP*(h-low),Vector3(SIDES[side]),_tile(kind,false),grid,Color.WHITE)
			used[material_index]=true
	var mesh:=ArrayMesh.new()
	for i:int in range(2):
		if not used[i]: continue
		var mat:Material=_material() if i==1 else PALETTE.get_material()
		if mat==null: return {}
		surfaces[i].set_material(mat)
		surfaces[i].commit(mesh)
	if not make_collision: return {"mesh":mesh,"collision":null}
	var faces:=mesh.get_faces()
	if faces.is_empty(): return {"mesh":mesh,"collision":null}
	var shape:=ConcavePolygonShape3D.new()
	shape.set_faces(faces)
	return {"mesh":mesh,"collision":shape}
