extends RefCounted
## Map-only discovery of connected, physically published walkable cells.
## Y remains part of each key; no surface-map reveal occurs below ground.
const STORE=preload("res://scripts/world/voxel_section_store.gd")
const NAV=preload("res://scripts/world/voxel_section_navigation.gd")
const ROOM=preload("res://scripts/world/connected_room_cells.gd")
const LIMIT:=24000
const BAND:=8
var cells: Dictionary={}
var _nearby_index:Dictionary={}
var _index_revision:int=-1
var temporary_floors: Dictionary={} # Original foot -> current crater foot; never serialized.
var revision:=0
var last:=Vector3i(99999,99999,99999)
var nav:=NAV.new()

static func band(y: int) -> int:
	return y>>3

# Restoration records traversed floor cells, not arbitrary altitude bands
# or camera-visible geometry. No full terrain scan on the phone.
func record_visited(foot:Vector3i)->bool:
	if cells.has(foot) or cells.size()>=LIMIT: return false
	cells[foot]=true
	revision+=1
	return true

func observe(world,at: Vector3) -> bool:
	var foot:=Vector3i(floori(at.x),floori(at.y+0.15),floori(at.z))
	if not world.is_underground(at): return false
	var stream: Node=world.stream
	var store: STORE=stream.streamer.world.voxels
	var admitted:=func(p:Vector3i)->bool:
		return stream.is_physics_ready(STORE.section_of(p)) and stream.is_physics_ready(STORE.section_of(p+Vector3i.DOWN)) and stream.is_physics_ready(STORE.section_of(p+Vector3i.UP))
	# Same connectivity as gameplay, but narrower discovery and physical
	# publication checks. Camera movement cannot reveal persistent map cells.
	var queue:=ROOM.collect(store,foot,10,3,300,admitted)
	var added:=false
	for p:Vector3i in queue:
		var permanent:=p
		if store.has_temporary(p): permanent=p+Vector3i.UP
		if not cells.has(permanent) and cells.size()<LIMIT:
			cells[permanent]=true
			added=true
	if added: revision+=1
	return added

# Bounded spatial query for both restored cave map and minimap. Build the
# index once per discovery revision, not for every redraw.
func nearby_cells(foot:Vector3i,radius:int,limit:int)->Array[Vector3i]:
	if _index_revision!=revision:
		_nearby_index.clear()
		for p:Vector3i in cells:
			var key:=Vector2i(p.x>>4,p.z>>4)
			if not _nearby_index.has(key): _nearby_index[key]=[]
			_nearby_index[key].append(p)
		_index_revision=revision
	var result:Array[Vector3i]=[]
	for z:int in range((foot.z-radius)>>4,((foot.z+radius)>>4)+1):
		for x:int in range((foot.x-radius)>>4,((foot.x+radius)>>4)+1):
			for p:Vector3i in _nearby_index.get(Vector2i(x,z),[]):
				if absi(p.x-foot.x)<=radius and absi(p.z-foot.z)<=radius: result.append(p)
	result.sort_custom(func(a:Vector3i,b:Vector3i)->bool:
		var da:int=absi(a.y-foot.y)
		var db:int=absi(b.y-foot.y)
		if da!=db: return da<db
		return a.distance_squared_to(foot)<b.distance_squared_to(foot))
	if result.size()>limit: result.resize(limit)
	result.reverse()
	return result

func display_cells() -> Dictionary:
	if temporary_floors.is_empty(): return cells
	var result:=cells.duplicate()
	for p: Vector3i in temporary_floors:
		if result.erase(p): result[temporary_floors[p]]=true
	return result

func floors() -> Array[int]:
	var levels: Dictionary={}
	for p: Vector3i in display_cells(): levels[band(p.y)]=true
	var result: Array[int]=[]
	for y: int in levels: result.append(y)
	result.sort()
	return result

func export_cells() -> Array:
	var result: Array=[]
	for p: Vector3i in cells: result.append([p.x,p.y,p.z])
	return result

func import_cells(raw: Variant, extent:int=1024) -> void:
	cells.clear()
	temporary_floors.clear()
	if raw is Array:
		for row in raw.slice(0,LIMIT):
			if not row is Array or row.size()!=3: continue
			if not (row[0] is int or row[0] is float) or not (row[1] is int or row[1] is float) or not (row[2] is int or row[2] is float): continue
			if not is_finite(float(row[0])) or not is_finite(float(row[1])) or not is_finite(float(row[2])): continue
			if absf(float(row[0]))>extent or absf(float(row[2]))>extent or absf(float(row[1]))>80: continue
			var p:=Vector3i(int(row[0]),int(row[1]),int(row[2]))
			cells[p]=true
	revision+=1
