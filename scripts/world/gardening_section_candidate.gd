extends RefCounted
## CPU-only section candidate for the existing physical store. Never publishes
## nodes, writes occupancy, or changes the current native mesher's default path.
## CODEX REVIEW: unit-face oracle; optimise only after exact seam parity.
const STORE=preload("res://scripts/world/voxel_section_store.gd")
const MESHER=preload("res://scripts/world/voxel_section_mesher.gd")
const PAD:=18
const PLANE:=PAD*PAD
const FULL:=0
const PATH:=1
const SOIL_DRY:=2
const SOIL_MOIST:=3

static func _index(p:Vector3i)->int:
	return (p.y+1)*PLANE+(p.z+1)*PAD+p.x+1

static func _height(material_id:int,shape_id:int)->int:
	return 0 if material_id==STORE.AIR else (10 if shape_id==FULL else 9)

## Shape pages are sparse local-index -> shape code, keyed by the existing
## signed section key, separate from material IDs. Pass private snapshots
## and a caller-owned publication revision, not a live mutable store.
static func build(store:STORE,section:Array,pages:Dictionary,revision:int)->Dictionary:
	if section.size()!=3 or revision<0: return {}
	for value:Variant in section:
		if not value is int: return {}
	var sx:int=section[0]
	var sy:int=section[1]
	var sz:int=section[2]
	var base:Array=[sx*STORE.SIZE,sy*STORE.SIZE,sz*STORE.SIZE]
	var offsets:Array[Vector3i]=[Vector3i.ZERO]
	offsets.append_array(MESHER.NORMALS)
	for offset:Vector3i in offsets:
		var key:=STORE.section_key(sx+offset.x,sy+offset.y,sz+offset.z)
		if not store.generated.has(key): return {}
		if not pages.has(key): continue
		if not pages[key] is Dictionary: return {}
		var page:Dictionary=pages[key]
		for index:Variant in page:
			if not index is int or index<0 or index>=STORE.VOLUME: return {}
			var kind:Variant=page[index]
			if not kind is int or kind<PATH or kind>SOIL_MOIST: return {}
	# The same occupancy/slabs as the production greedy path, including
	# ordinary edits and temporary air. Missing sections never become air.
	var occupancy:=MESHER.new()._padded(store,sx,sy,sz)
	var shapes:=PackedByteArray()
	shapes.resize(PAD*PAD*PAD)
	var has_shape:=false
	for y:int in range(-1,17):
		for z:int in range(-1,17):
			for x:int in range(-1,17):
				var outside:int=int(x<0 or x>=16)+int(y<0 or y>=16)+int(z<0 or z>=16)
				if outside>1: continue # no diagonal needed for cardinal faces
				var p:=Vector3i(x,y,z)
				var gx:int=base[0]+x
				var gy:int=base[1]+y
				var gz:int=base[2]+z
				var page:Dictionary=pages.get(STORE.section_key_at(gx,gy,gz),{})
				var kind:int=page.get(STORE.local_index_xyz(gx,gy,gz),FULL)
				if kind==FULL: continue
				var i:=_index(p)
				if occupancy[i]==STORE.AIR: return {} # stale shape/temporary removal
				shapes[i]=kind
				has_shape=true
	# A shape-free section stays on the normal greedy/native path.
	if not has_shape: return {"mode":"greedy","section":section.duplicate(),"revision":revision}
	var rows:Array=[]
	var triangles:=PackedVector3Array()
	for y:int in range(16):
		for z:int in range(16):
			for x:int in range(16):
				var p:=Vector3i(x,y,z)
				var i:=_index(p)
				var material_id:int=occupancy[i]
				if material_id==STORE.AIR: continue
				var kind:int=shapes[i]
				var height:=_height(material_id,kind)
				# No suspended full block above recessed soil/path; ordinary
				# building must restore support in the same staged transaction.
				if kind!=FULL and occupancy[i+PLANE]!=STORE.AIR: return {}
				if shapes[i-PLANE]!=FULL: return {}
				for face:int in range(6):
					var normal:Vector3i=MESHER.NORMALS[face]
					var ni:=_index(p+normal)
					var low:=0
					var high:=height
					if face==2:
						if occupancy[ni]!=STORE.AIR: continue
						low=height
					elif face==3:
						if occupancy[ni]!=STORE.AIR: continue
						high=0
					else:
						low=_height(occupancy[ni],shapes[ni])
						if low>=high: continue
					# Local cell, original palette ID, separate shape and exact
					# integer tenth-unit bounds. Original atlas adapter can
					# derive its usual face tile from these cell coordinates.
					rows.append({"cell":p,"face":face,"material":material_id,"shape":kind,"low":low,"high":high})
					triangles.append_array(_face(p,face,low,high))
	return {"mode":"mixed","section":section.duplicate(),"revision":revision,"faces":rows,"triangles":triangles}

static func _face(p:Vector3i,face:int,low:int,high:int)->PackedVector3Array:
	var x:=float(p.x)
	var y:=float(p.y)
	var z:=float(p.z)
	var bottom:=y+float(low)/10.0
	var top:=y+float(high)/10.0
	var a:Vector3
	var b:Vector3
	var c:Vector3
	var d:Vector3
	if face<2:
		var xx:=x+(1.0 if face==0 else 0.0)
		a=Vector3(xx,bottom,z)
		b=Vector3(xx,bottom,z+1)
		c=Vector3(xx,top,z+1)
		d=Vector3(xx,top,z)
	elif face<4:
		a=Vector3(x,top,z)
		b=Vector3(x+1,top,z)
		c=Vector3(x+1,top,z+1)
		d=Vector3(x,top,z+1)
	else:
		var zz:=z+(1.0 if face==4 else 0.0)
		a=Vector3(x,bottom,zz)
		b=Vector3(x+1,bottom,zz)
		c=Vector3(x+1,top,zz)
		d=Vector3(x,top,zz)
	if (b-a).cross(c-a).dot(Vector3(MESHER.NORMALS[face]))>0.0:
		var swap:=b
		b=d
		d=swap
	return PackedVector3Array([a,b,c,a,c,d])
