extends RefCounted
## Deterministic small Goblin camps. No scene allocation, random state or
## float world coordinates in the planner. Existing geography is untouched.
const SPACING:int=128
const RADIUS:int=5
const REGION_LIMIT:int=7812499999218
const MOUNTAIN=preload("res://scripts/world/continental_mountain_site.gd")
const ROLES:Array[String]=["patrol","guard_post","temple","plaza"]
const POSTS:Array[Vector2i]=[Vector2i(-3,0),Vector2i(3,0),Vector2i(0,-3),Vector2i(0,3)]

static func _in_protected_region(x:int,z:int)->bool:
	return x>=-512 and x<512 and z>=-512 and z<512

static func plan(source,rx:int,rz:int)->Dictionary:
	if rx < -REGION_LIMIT or rx > REGION_LIMIT or rz < -REGION_LIMIT or rz > REGION_LIMIT: return {}
	var seed:int=source.geography.world_seed
	var digest:PackedByteArray=("%d:goblin-camp-v1:%d:%d" % [seed,rx,rz]).sha256_buffer()
	# One candidate per cell; keep occupied camps sparse.
	if int(digest[0])%3!=0: return {}
	for attempt in range(4):
		var x:int=rx*SPACING+24+int(digest[1+attempt])%80
		var z:int=rz*SPACING+24+int(digest[5+attempt])%80
		if _in_protected_region(x,z) or (absi(x-MOUNTAIN.CENTER.x)<MOUNTAIN.HALF.x+MOUNTAIN.FALLOFF+16 and absi(z-MOUNTAIN.CENTER.y)<MOUNTAIN.HALF.y+MOUNTAIN.FALLOFF+16): continue
		var sample:Dictionary=source.column(x,z)
		var y:int=sample.height
		if y<=0 or y>=40 or sample.biome not in ["grassland","forest","dense_forest","coast"]: continue
		var ok:bool=true
		for dx in range(-RADIUS,RADIUS+1):
			for dz in range(-RADIUS,RADIUS+1):
				# Only naturally flat, dry ground. Do not terraform the seed.
				if int(source.column(x+dx,z+dz).height)!=y: ok=false
			if not ok: break
		if not ok: continue
		var id:String="goblin_camp_v1:%d:%d:%d" % [seed,rx,rz]
		var markers:Array=[]
		for i in range(ROLES.size()):
			var d:Vector2i=POSTS[i]
			markers.append({"id":id+":"+str(i),"role":ROLES[i],"cell":[x+d.x,y,z+d.y]})
		return {"id":id,"cell":[x,y,z],"markers":markers}
	return {}

# A low timber palisade with four walk-through openings. Generated cells
# are ordinary editable voxels, never a second mesh or collider owner.
static func material_at(camp:Dictionary,x:int,y:int,z:int)->int:
	if camp.is_empty(): return 0
	var cell:Array=camp.cell
	var dx:int=absi(x-cell[0])
	var dz:int=absi(z-cell[2])
	var dy:int=y-cell[1]
	if dx>RADIUS or dz>RADIUS or dy<0 or dy>1: return 0
	if (dx==RADIUS and dz>=2) or (dz==RADIUS and dx>=2):
		return 7 if dy==0 or (dx==RADIUS and dz==RADIUS) else 0
	return 0

static func overlaps(camp:Dictionary,x:int,z:int,padding:int=0)->bool:
	if camp.is_empty(): return false
	var cell:Array=camp.cell
	return absi(x-cell[0])<=RADIUS+padding and absi(z-cell[2])<=RADIUS+padding
