extends RefCounted
## Compact occupancy IDs remain unchanged. Sparse surface shape overrides
## follow the same logical section key and worker snapshot as occupancy.
## No independent save file. Only the owning physical stream may mutate.
const STORE=preload("res://scripts/world/voxel_section_store.gd")
const GEO=preload("res://scripts/world/gardening_surface_geometry.gd")
const MESHER=preload("res://scripts/world/voxel_section_mesher.gd")
const ISLAND_ATLAS=preload("res://scripts/world/island_atlas_mesh.gd")
const GREEDY_ATLAS=preload("res://scripts/voxel/greedy_mesher.gd")
const MAX_SHAPES:=4096
const KINDS:Array[String]=["path","soil_dry","soil_moist"]
const MATERIALS:Array[String]=["air","grass","dirt","stone","sand","snow","leaves","wood"]
const SIDES:Array[Vector3i]=[Vector3i.FORWARD,Vector3i.RIGHT,Vector3i.BACK,Vector3i.LEFT]

static func valid_cell(p:Vector3i)->bool:
	return absi(p.x)<65536 and absi(p.z)<65536 and absi(p.y)<=128

static func encode(shapes:Dictionary)->Array:
	var rows:Array=[]
	var keys:Array=shapes.keys()
	keys.sort()
	for key:String in keys:
		var parts:=key.split(":")
		var section:=Vector3i(int(parts[0]),int(parts[1]),int(parts[2]))
		var indices:Array=shapes[key].keys()
		indices.sort()
		for index:int in indices:
			var p:=STORE.block_at(section,index)
			rows.append([p.x,p.y,p.z,shapes[key][index]])
	return rows

static func decode(raw:Variant)->Dictionary:
	if not raw is Array or raw.size()>MAX_SHAPES: return {}
	var shapes:Dictionary={}
	for row:Variant in raw:
		if not row is Array or row.size()!=4 or row[3] not in KINDS: return {}
		for i:int in range(3):
			if typeof(row[i]) not in [TYPE_INT,TYPE_FLOAT] or not is_finite(float(row[i])) or absf(float(row[i]))>=65536 or int(row[i])!=row[i]: return {}
		var p:=Vector3i(int(row[0]),int(row[1]),int(row[2]))
		if not valid_cell(p): return {}
		var key:=STORE.section_key_at(p.x,p.y,p.z)
		var index:=STORE.local_index(p)
		if not shapes.has(key): shapes[key]={}
		if shapes[key].has(index): return {}
		shapes[key][index]=row[3]
	return {"shapes":shapes}

static func sample(store:STORE,p:Vector3i)->String:
	var key:=STORE.section_key_at(p.x,p.y,p.z)
	if not store.generated.has(key): return "unready"
	var id:=store.voxel_at(p)
	if id<0 or id>=MATERIALS.size(): return "unready"
	var kind:String=store.surface_shapes.get(key,{}).get(STORE.local_index(p),"")
	if kind!="":
		if kind not in KINDS or id not in [1,2]: return "unready"
		return kind
	return MATERIALS[id]

static func relevant(store:STORE,section:Vector3i)->bool:
	for offset:Vector3i in [Vector3i.ZERO,Vector3i.UP,Vector3i.DOWN,Vector3i.LEFT,Vector3i.RIGHT,Vector3i.FORWARD,Vector3i.BACK]:
		var p:=section+offset
		if store.surface_shapes.has(STORE.section_key(p.x,p.y,p.z)): return true
	return false

## Prepare only the changed face cells on the worker. Whole original
## greedy rectangles stay unchanged unless they contain a lowered cell.
## Each exposed lip is owned by the higher solid cell's section.
## CODEX REVIEW: merge surviving subrectangles and fractional lips after
## profiling; the conservative split applies only to affected quads.
static func prepare(store:STORE,section:Vector3i,quads:Variant)->Dictionary:
	if not relevant(store,section): return {"active":false}
	var key:=STORE.section_key(section.x,section.y,section.z)
	var origin:=section*STORE.SIZE
	var patch:Dictionary={}
	var halo:Dictionary={}
	var lips:Array=[]
	for index:int in store.surface_shapes.get(key,{}):
		var p:=STORE.block_at(section,index)
		var kind:=sample(store,p)
		if kind not in KINDS or sample(store,p+Vector3i.UP)!="air" or sample(store,p+Vector3i.DOWN) in ["air","unready"]: return {}
		patch[p-origin]=kind
		for d:Vector3i in MESHER.NORMALS:
			var neighbour:=sample(store,p+d)
			if neighbour=="unready": return {}
			halo[p+d-origin]=neighbour
	# Only inspect horizontal neighbour cells touched by sparse overrides,
	# including a lowered cell on the other side of a section boundary.
	for offset:Vector3i in [Vector3i.ZERO,Vector3i.LEFT,Vector3i.RIGHT,Vector3i.FORWARD,Vector3i.BACK]:
		var other:=section+offset
		var other_key:=STORE.section_key(other.x,other.y,other.z)
		for index:int in store.surface_shapes.get(other_key,{}):
			var p:=STORE.block_at(other,index)
			for side:int in range(4):
				var higher:=p-SIDES[side]
				if STORE.section_of(higher)!=section or patch.has(higher-origin): continue
				var kind:=sample(store,higher)
				if kind=="unready": return {}
				if kind!="air" and kind not in KINDS:
					var tile:=4
					var edits:Dictionary=store.edits.get(key,{})
					var edit_id:int=int(edits.get(STORE.local_index(higher),0))
					if edit_id>0 and edit_id<ISLAND_ATLAS.EDIT_TILES.size(): tile=ISLAND_ATLAS.EDIT_TILES[edit_id]
					lips.append({"cell":higher-origin,"side":side,"kind":kind,"island_tile":tile})
	if patch.is_empty() and lips.is_empty(): return {"active":false}
	if store.city_floors.has(key): return {}
	var filtered:Array=[]
	var original:Array=MESHER.unpack_quads(quads) if quads is PackedInt32Array else quads
	for quad:Array in original:
		var group:Vector3i=quad[0]
		var affected:=false
		for v:int in range(int(quad[2]),int(quad[2])+int(quad[4])):
			for u:int in range(int(quad[1]),int(quad[1])+int(quad[3])):
				if patch.has(MESHER._local(group.x,group.y,u,v)):
					affected=true
					break
			if affected: break
		if not affected:
			filtered.append(quad)
			continue
		for v:int in range(int(quad[2]),int(quad[2])+int(quad[4])):
			var u:int=int(quad[1])
			var end:int=u+int(quad[3])
			while u<end:
				if patch.has(MESHER._local(group.x,group.y,u,v)):
					u+=1
					continue
				var start:=u
				while u<end and not patch.has(MESHER._local(group.x,group.y,u,v)): u+=1
				filtered.append([group,start,v,u-start,1])
	return {"active":true,"base_quads":filtered,"patch":patch,"halo":halo,"lips":lips}

static func surface_height(store:STORE,p:Vector3i)->float:
	var kind:=sample(store,p)
	if kind in ["unready","air"]: return INF
	return float(p.y)+GEO.height(kind)

static func lip_mesh(lips:Array,island:bool=false,origin:Vector3=Vector3.ZERO)->ArrayMesh:
	if lips.is_empty(): return null
	var st:=SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for row:Dictionary in lips:
		var p:=Vector3(row.cell)
		var side:int=row.side
		var a:=p+Vector3(0,0.9,0)
		var b:=p+Vector3(1,0.9,0)
		match side:
			1:
				a=p+Vector3(1,0.9,0)
				b=p+Vector3(1,0.9,1)
			2:
				a=p+Vector3(1,0.9,1)
				b=p+Vector3(0,0.9,1)
			3:
				a=p+Vector3(0,0.9,1)
				b=p+Vector3(0,0.9,0)
		if island:
			var c:=b+Vector3.UP*0.1
			var d:=a+Vector3.UP*0.1
			if (b-a).cross(c-a).dot(Vector3(SIDES[side]))<0:
				var swap:=b
				b=d
				d=swap
			ISLAND_ATLAS._emit(st,a,b,c,d,origin,int(row.island_tile),"x" if side in [1,3] else "z")
		else:
			GEO._quad(st,Vector3.ZERO,p,a,b,b+Vector3.UP*0.1,a+Vector3.UP*0.1,Vector3(SIDES[side]),GEO._tile(row.kind,false),4,Color.WHITE)
	if island: st.generate_normals()
	st.set_material(GREEDY_ATLAS.material() if island else GEO.PALETTE.get_material())
	return st.commit()

## Main-thread allocation. Use original base mesh/material unchanged on
## unaffected faces, and shared garden atlas surfaces only on the patch.
## One resulting collider is made from these exact visible triangles.
## Native full-cube validation cannot validate fractional vertices; do
## not label this measured fallback as native Voxel Tools collision.
static func build(data:Dictionary,mesher,architecture:String,base_material:Material)->Dictionary:
	var info:Dictionary=data.get("garden_geometry",{})
	if not info.get("active",false): return {}
	var result:=ArrayMesh.new()
	var island:bool=data.has("island_top_tiles")
	var visual:=ArrayMesh.new() if island else result
	var base_data:Dictionary={"quads":info.base_quads,"section":data.section}
	var base:ArrayMesh=mesher.publish_mesh(base_data,architecture)
	if not info.base_quads.is_empty() and base==null: return {}
	if base!=null:
		for i:int in range(base.get_surface_count()):
			result.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,base.surface_get_arrays(i))
			result.surface_set_material(result.get_surface_count()-1,base_material)
	if island and not info.base_quads.is_empty():
		var atlas_data:=base_data.duplicate()
		for field:String in ["island_top_tiles","island_heights","island_edits"]:
			if not data.has(field): return {}
			atlas_data[field]=data[field]
		var atlas:=ISLAND_ATLAS.build(atlas_data)
		if atlas==null: return {}
		for i:int in range(atlas.get_surface_count()):
			visual.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,atlas.surface_get_arrays(i))
			visual.surface_set_material(visual.get_surface_count()-1,GREEDY_ATLAS.material())
	if not info.patch.is_empty():
		var halo:Dictionary=info.halo
		var sample_local:=func(p:Vector3i)->String: return str(halo.get(p,"unready"))
		var patch:=GEO.build(info.patch,sample_local,Vector3i.ZERO,false)
		if patch.is_empty(): return {}
		var mesh:ArrayMesh=patch.mesh
		for i:int in range(mesh.get_surface_count()):
			result.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,mesh.surface_get_arrays(i))
			result.surface_set_material(result.get_surface_count()-1,mesh.surface_get_material(i))
			if island:
				visual.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,mesh.surface_get_arrays(i))
				visual.surface_set_material(visual.get_surface_count()-1,mesh.surface_get_material(i))
	var lips:=lip_mesh(info.lips)
	if lips!=null:
		result.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,lips.surface_get_arrays(0))
		result.surface_set_material(result.get_surface_count()-1,lips.surface_get_material(0))
		if island:
			var origin:=Vector3(data.section[0]*16,data.section[1]*16,data.section[2]*16)
			var atlas_lips:=lip_mesh(info.lips,true,origin)
			if atlas_lips==null: return {}
			visual.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,atlas_lips.surface_get_arrays(0))
			visual.surface_set_material(visual.get_surface_count()-1,GREEDY_ATLAS.material())
	if result.get_surface_count()==0 or visual.get_surface_count()==0: return {}
	var collision:=result.create_trimesh_shape()
	if collision==null: return {}
	return {"mesh":result,"visual":visual,"collision":collision}
