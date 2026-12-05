extends RefCounted
## Procedural crop and sapling art, sharing the original Outpost atlas.
## Deterministic by logical cell, world seed and growth stage. No scene
## timer, random reroll on reload, new material per plant or crop physics.
const PALETTE=preload("res://scripts/voxel/voxel_palette.gd")
static var cache:Dictionary={}
const MAX_CACHE:=96

static func _variant(seed:int,cell:Vector3i,crop:String)->int:
	return posmod(seed%65521+cell.x*71+cell.y*17+cell.z*101+crop.length()*19,8)

static func _box(st:SurfaceTool,at:Vector3,size:Vector3,tile:int,tint:Color=Color.WHITE)->void:
	PALETTE.box(st,at,size,tile,tile,tile,tint)

## CODEX REVIEW: use shared MultiMesh batches when integrating field
## population. A small cache limits material/mesh creation to eight
## variants per species/stage; do not spawn one process node per crop.
static func build(crop:String,stage:int,world_seed:int,cell:Vector3i)->ArrayMesh:
	if crop not in ["herb","berry","oak"] or stage<1 or stage>4: return null
	var variant:=_variant(world_seed,cell,crop)
	var key:="%s:%d:%d" % [crop,stage,variant]
	if cache.has(key): return cache[key]
	var st:=SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var scale:=0.35+float(stage)*0.16
	var tint:=Color.WHITE.lerp(Color("c4e0a4"),float(variant%4)*0.10)
	match crop:
		"herb":
			var h:=0.30*scale
			_box(st,Vector3(0,h*0.5,0),Vector3(0.07,h,0.07),9,tint)
			for i:int in range(3+stage):
				var angle:=float(i)*TAU/float(3+stage)+float(variant)*0.3
				var at:=Vector3(cos(angle)*0.19*scale,h*(0.55+float(i%2)*0.42),sin(angle)*0.19*scale)
				_box(st,at,Vector3(0.22,0.075,0.16)*scale,1 if i%2==0 else 9,tint)
			if stage==4: _box(st,Vector3(0,h+0.05,0),Vector3(0.12,0.09,0.12),13)
		"berry":
			var h:=0.42*scale
			_box(st,Vector3(0,h*0.5,0),Vector3(0.11,h,0.11)*Vector3(scale,1,scale),8)
			for i:int in range(4+stage):
				var angle:=float(i)*TAU/float(4+stage)+float(variant)*0.23
				var at:=Vector3(cos(angle)*0.22*scale,h*(0.65+float(i%3)*0.20),sin(angle)*0.22*scale)
				_box(st,at,Vector3(0.26,0.20,0.26)*scale,9 if i%2==0 else 10,tint)
				if stage==4 and i%2==0:
					_box(st,at+Vector3(cos(angle)*0.09,0.1,sin(angle)*0.09),Vector3.ONE*0.10,14)
		"oak":
			var h:=0.18+float(stage)*0.24
			_box(st,Vector3(0,h*0.5,0),Vector3(0.10+stage*0.022,h,0.10+stage*0.022),8)
			for i:int in range(3+stage):
				var angle:=float(i)*TAU/float(3+stage)+float(variant)*0.29
				var at:=Vector3(cos(angle)*0.20*scale,h*(0.77+float(i%2)*0.18),sin(angle)*0.20*scale)
				_box(st,at,Vector3(0.28,0.24,0.28)*scale,9 if i%2==0 else 10,tint)
			# Mature sapling is a promotion candidate, not yet a full
			# harvestable tree. Live tree placement must own its footprint.
	var mesh:=PALETTE.create_mesh(st)
	mesh.surface_set_material(0,PALETTE.get_material())
	if cache.size()>=MAX_CACHE: cache.erase(cache.keys()[0])
	cache[key]=mesh
	return mesh

static func hoe()->MeshInstance3D:
	var st:=SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	PALETTE.box(st,Vector3(0,-0.25,0),Vector3(0.10,0.95,0.10),8,8,8)
	PALETTE.box(st,Vector3(0,-0.72,0.09),Vector3(0.17,0.16,0.20),4,4,4)
	PALETTE.box(st,Vector3(0,-0.76,0.22),Vector3(0.35,0.10,0.27),4,4,4,Color("bfc4be"))
	return PALETTE.as_instance(st,"StoneHoeArt")
