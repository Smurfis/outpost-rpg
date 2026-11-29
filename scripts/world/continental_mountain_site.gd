extends RefCounted
## Reuse the original Skeletal City three-level spiral and WFC/BSP city.
## A bounded mountain is part of the terrain height field; the rooms are
## carved into that same section occupancy, never a separate scene mesh.
const MOUNTAIN = preload("res://scripts/world/skeletal_city_mountain_plan.gd")
const CITY = preload("res://scripts/world/terrain_city_lab_plan.gd")
const STORE = preload("res://scripts/world/voxel_section_store.gd")
const CENTER := Vector2i(640,708)
const ORIGIN := Vector3i(640,42,768)
const HALF := Vector2i(56,92)
const FALLOFF := 64
const TOP := 72
const MATERIALS := [3,4,3,3,7,6,7]
var plan: Dictionary = {}
var attempted := false
var patches: Dictionary = {}
var city_floors: PackedInt32Array

static func height_at(base: int,x: int,z: int) -> int:
	var dx := maxf(0.0,absf(float(x-CENTER.x))-HALF.x)
	var dz := maxf(0.0,absf(float(z-CENTER.y))-HALF.y)
	var weight := 1.0-smoothstep(0.0,float(FALLOFF),Vector2(dx,dz).length())
	if weight<=0.0: return base
	# Smooth uplift blends into existing geography, with a rounded summit.
	var summit := TOP-roundi(5.0*minf(1.0,Vector2(float(x-CENTER.x)/HALF.x,float(z-CENTER.y)/HALF.y).length()))
	return maxi(base,roundi(lerpf(float(base),float(summit),weight)))

static func intersects(sx: int,sy: int,sz: int) -> bool:
	return sx*16+15>=CENTER.x-HALF.x-FALLOFF and sx*16<=CENTER.x+HALF.x+FALLOFF and sz*16+15>=CENTER.y-HALF.y-FALLOFF and sz*16<=CENTER.y+HALF.y+FALLOFF and sy>=-2 and sy<=4

func _put(p: Vector3i,material: int) -> void:
	var key := STORE.section_key_at(p.x,p.y,p.z)
	if not patches.has(key): patches[key] = {}
	patches[key][STORE.local_index(p)] = material

func _path(blueprint: CITY,start: Vector2i,goal: Vector2i) -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	if not blueprint.walkable(start) or not blueprint.walkable(goal): return result
	var queue: Array[Vector2i] = [start]
	var previous: Dictionary = {start:start}
	var i := 0
	while i<queue.size():
		var p := queue[i]
		i+=1
		if p==goal: break
		for d in CITY.DIRS:
			var q: Vector2i = p+d
			if previous.has(q) or not blueprint.walkable(q): continue
			if absi(blueprint.height_at(q)-blueprint.height_at(p))>1: continue
			previous[q]=p
			queue.append(q)
	if not previous.has(goal): return result
	var at := goal
	while at!=start:
		result.push_front(at)
		at=previous[at]
	result.push_front(start)
	return result

# Select explicit encounter posts on the existing city's connected road
# network. Large mounts require a flat 3x3 clear patch, not a house doorway.
func _open_post(blueprint: CITY,p: Vector2i,wide: bool,tall: bool=false) -> bool:
	var h:=blueprint.height_at(p)
	var radius:=1 if wide else 0
	for z in range(-radius,radius+1):
		for x in range(-radius,radius+1):
			var q:=p+Vector2i(x,z)
			if not blueprint.walkable(q) or blueprint.height_at(q)!=h: return false
			for y in range(h+1,h+(5 if tall else 3)):
				if blueprint.blocks.has(Vector3i(q.x,y,q.y)): return false
	return true

func _add_occupation_posts(blueprint: CITY,streets: Array[Vector2i],offset: Vector3i,seed_value: int,encounters: Array[Dictionary]) -> void:
	var used: Array[Vector2i]=[]
	var occupied: Dictionary={}
	for marker: Dictionary in encounters:
		var local: Vector3i=marker.position-offset
		occupied[Vector2i(local.x,local.z)]=true
	# Explicit occupation posts, not reclassification of ordinary buildings.
	var roles: Array[String]=["gatehouse","temple","plaza","outdoor_patrol"]
	for index in roles.size():
		var role:=roles[index]
		var wanted:=streets[mini(streets.size()-1,int(float(streets.size()-1)*float(index+1)/5.0))]
		var best:=Vector2i(-1,-1)
		var score:=INF
		for z in range(2,CITY.SIZE-2):
			for x in range(2,CITY.SIZE-2):
				var p:=Vector2i(x,z)
				if p.distance_squared_to(wanted)>144 or not _open_post(blueprint,p,role in ["outdoor_patrol","siege_encounter"],role=="siege_encounter"): continue
				if streets.has(p) or occupied.has(p): continue
				var separated:=true
				for other in used:
					if p.distance_squared_to(other)<36: separated=false
				if not separated: continue
				var d:=float(p.distance_squared_to(wanted))
				if d>=score: continue
				# Verify the post can reach the same street as the player.
				if _path(blueprint,p,wanted).is_empty(): continue
				score=d
				best=p
		if best.x<0: continue
		used.append(best)
		var row: Dictionary={"id":"skeletal:%d:occupation:%s" % [seed_value,role],"role":role,"position":offset+Vector3i(best.x,blueprint.height_at(best)+1,best.y),"kind":"occupation_post"}
		encounters.append(row)
	# Search the connected street network for an actual siege arena, not
	# merely near the keep (which may be roofed or obstructed).
	var best_siege:=Vector2i(-1,-1)
	var best_cells: Array[Vector3i]=[]
	var best_score:=-1.0
	for z in range(3,CITY.SIZE-3):
		for x in range(3,CITY.SIZE-3):
			var p:=Vector2i(x,z)
			if not _open_post(blueprint,p,true,true) or occupied.has(p): continue
			var near:=INF
			var road:=Vector2i.ZERO
			for q: Vector2i in streets:
				var d:=float(p.distance_squared_to(q))
				if d<near:
					near=d
					road=q
			if near>64.0: continue
			var separate:=true
			for q in used:
				if p.distance_squared_to(q)<16: separate=false
			if not separate: continue
			var cells: Array[Vector3i]=[]
			for dz in range(-6,7):
				for dx in range(-6,7):
					var q:=p+Vector2i(dx,dz)
					if dx*dx+dz*dz>36 or not blueprint.roads.has(q): continue
					if blueprint.height_at(q)!=blueprint.height_at(p) or not _open_post(blueprint,q,false,true): continue
					cells.append(offset+Vector3i(q.x,blueprint.height_at(q),q.y))
			if cells.size()<4: continue
			var score:=float(cells.size())-near*0.1
			if score<=best_score or _path(blueprint,p,road).is_empty(): continue
			best_score=score
			best_siege=p
			best_cells=cells
	if best_siege.x>=0:
		encounters.append({"id":"skeletal:%d:occupation:siege_encounter" % seed_value,"role":"siege_encounter","position":offset+Vector3i(best_siege.x,blueprint.height_at(best_siege)+1,best_siege.y),"kind":"occupation_post","impact_cells":best_cells})

func build(seed_value: int,surface: Callable) -> bool:
	if attempted: return not plan.is_empty()
	attempted=true
	var mountain: Dictionary = MOUNTAIN.new().generate(seed_value,ORIGIN)
	var blueprint := CITY.new()
	if not blueprint.generate(seed_value,1,2,"dwarven"): return false
	var gate := Vector2i(44,CITY.SIZE-1)
	var streets := _path(blueprint,gate,blueprint.goal)
	if streets.is_empty(): return false
	var landing: Vector3i = mountain.exit_route.back()
	var offset := Vector3i(landing.x-gate.x,landing.y-blueprint.height_at(gate)-1,landing.z-1-gate.y)
	var top_local := 0
	for p: Vector3i in blueprint.blocks: top_local=maxi(top_local,p.y)
	var ceiling := offset.y+top_local+4
	# Ensure the original solid mountain has a roof over the whole city.
	for z in CITY.SIZE:
		for x in CITY.SIZE:
			if int(surface.call(offset.x+x,offset.z+z))<ceiling+4: return false
	city_floors.resize(CITY.SIZE*CITY.SIZE)
	# Carve the cavern down to its actual WFC floor, then restore its
	# buildings and floor materials from the already validated blueprint.
	for z in CITY.SIZE:
		for x in CITY.SIZE:
			var foot := offset.y+blueprint.height_at(Vector2i(x,z))+1
			city_floors[z*CITY.SIZE+x]=foot
			for y in range(foot,ceiling): _put(Vector3i(offset.x+x,y,offset.z+z),STORE.AIR)
	for p: Vector3i in blueprint.blocks:
		_put(offset+p,MATERIALS[int(blueprint.blocks[p])])
	for p: Vector3i in mountain.air: _put(p,STORE.AIR)
	for p: Vector3i in mountain.supports: _put(p,3)
	# Extend the old gateway sideways until it reaches the actual slope.
	# This creates a horizontal entrance through the mountain face, not
	# an open trench or a staircase floating above the surrounding land.
	var gateway: Vector3i = mountain.gateway
	var portal_x := gateway.x
	while portal_x<CENTER.x+HALF.x+FALLOFF and int(surface.call(portal_x,gateway.z))>gateway.y:
		portal_x+=1
	if int(surface.call(portal_x,gateway.z))>gateway.y:
		patches.clear()
		return false
	var route: Array[Vector3i] = []
	for x in range(portal_x,gateway.x,-1):
		route.append(Vector3i(x,gateway.y,gateway.z))
		for dz in range(-2,3):
			_put(Vector3i(x,gateway.y-1,gateway.z+dz),3)
			for dy in range(4): _put(Vector3i(x,gateway.y+dy,gateway.z+dz),STORE.AIR)
	var portal_count := route.size()
	for key in ["entrance_route","spiral_route","exit_route"]:
		for p: Vector3i in mountain[key]:
			if route.is_empty() or route.back()!=p: route.append(p)
	var descent_count := route.size()
	for p: Vector2i in streets:
		route.append(offset+Vector3i(p.x,blueprint.height_at(p)+1,p.y))
	var encounters: Array[Dictionary]=[]
	# Reoccupation of the ruined dwarven city: preserve its architecture.
	# Spawn markers come from its actual building/road semantics, not a
	# second city planner or random points in the solid mountain.
	for marker: Dictionary in blueprint.population_markers:
		var row: Dictionary=marker.duplicate(true)
		row.id="skeletal:%d:" % seed_value+str(marker.id)
		row.position=offset+Vector3i(marker.position)
		encounters.append(row)
	_add_occupation_posts(blueprint,streets,offset,seed_value,encounters)
	plan={"encounters":encounters,"gateway":route.front(),"route":route,"portal_count":portal_count,"descent_count":descent_count,"keep":route.back(),"city_offset":offset,"ceiling":ceiling,"spiral":mountain.spiral_route}
	return true

func apply(snapshot: Dictionary,sx: int,sy: int,sz: int) -> Dictionary:
	var key := STORE.section_key(sx,sy,sz)
	if not patches.has(key): return snapshot
	var cells: PackedByteArray
	if snapshot.has("uniform"):
		cells.resize(STORE.VOLUME)
		cells.fill(int(snapshot.uniform))
	else:
		cells=snapshot.data.duplicate()
	for index: int in patches[key]: cells[index]=int(patches[key][index])
	return {"data":cells}

## Exact blueprint floor elevations, extended one section beyond the city
## perimeter to provide a capped rock border. Immutable after build.
func presentation_floors(sx: int,sz: int) -> PackedInt32Array:
	var result:=PackedInt32Array()
	if plan.is_empty(): return result
	var origin: Vector3i=plan.city_offset
	if sx*16+15<origin.x-16 or sx*16>=origin.x+CITY.SIZE+16 or sz*16+15<origin.z-16 or sz*16>=origin.z+CITY.SIZE+16: return result
	result.resize(256)
	for z in 16:
		for x in 16:
			var lx:=clampi(sx*16+x-origin.x,0,CITY.SIZE-1)
			var lz:=clampi(sz*16+z-origin.z,0,CITY.SIZE-1)
			result[z*16+x]=city_floors[lz*CITY.SIZE+lx]
	return result
