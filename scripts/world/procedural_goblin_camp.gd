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
