extends RefCounted
## Read-only access manifest derived from the existing settlement generator.
## Runs on the site-plan worker's private source, never live occupancy.
## No new city layout, edits, colliders, save identity or teleport shortcut.
const WORLD=preload("res://scripts/world/expansion_voxel_world.gd")
const DATA=preload("res://scripts/world/expansion_terrain_data.gd")
const STORE=preload("res://scripts/world/voxel_section_store.gd")
const NAV=preload("res://scripts/world/voxel_section_navigation.gd")
const APPROACH_RADIUS:=16
const APPROACH_BUDGET:=1024
const LOOKAHEAD:=16
const PREFETCH_CAP:=8
var sample_world:WORLD
var nav:=NAV.new()

func _ensure(p:Vector3i)->void:
	sample_world.ensure_section(STORE.section_of(p))

func _walkable(p:Vector3i)->bool:
	for q:Vector3i in [p+Vector3i.DOWN,p,p+Vector3i.UP]: _ensure(q)
	return nav.walkable(sample_world.voxels,p)

func _edge(a:Vector3i,b:Vector3i)->bool:
	if not _walkable(a) or not _walkable(b): return false
	for p:Vector3i in [a,b]:
		_ensure(Vector3i(p.x,maxi(a.y,b.y)+1,p.z))
	return nav.transition(sample_world.voxels,a,b)

func _approach(gateway:Vector3i)->Array[Vector3i]:
	# Existing gateway extends east out of the mountain. Find a genuine
	# dry surface approach instead of assuming the first outside tile
	# has the same height. Never alter the slope to manufacture success.
	var queue:Array[Vector3i]=[gateway]
	var prev:Dictionary={gateway:gateway}
	var cursor:=0
	while cursor<queue.size() and cursor<APPROACH_BUDGET:
		var p:Vector3i=queue[cursor]
		cursor+=1
		if p.x>=gateway.x+8 and p.y==int(sample_world.terrain.column(p.x,p.z).height):
			var route:Array[Vector3i]=[p]
			while p!=gateway:
				p=prev[p]
				route.append(p)
			return route
		for d:Vector2i in NAV.DIRS:
			for dy:int in [0,-1,1]:
				var q:=p+Vector3i(d.x,dy,d.y)
				if prev.has(q) or q.x<gateway.x or absi(q.x-gateway.x)>APPROACH_RADIUS or absi(q.z-gateway.z)>APPROACH_RADIUS or q.y<0: continue
				if not _edge(p,q): continue
				prev[q]=p
				queue.append(q)
	return []

func build(source:DATA)->Dictionary:
	var site=source.underground_site
	if site==null or site.plan.is_empty(): return {}
	sample_world=WORLD.new(source.geography.world_seed,source.profile)
	sample_world.terrain=source
	var route:Array[Vector3i]=[]
	for p:Vector3i in site.plan.route:
		if route.is_empty() or route.back()!=p: route.append(p)
	if route.is_empty() or route.front()!=site.plan.gateway or route.back()!=site.plan.keep: return {}
	var gateway:Vector3i=route.front()
	var gateway_valid:=_walkable(gateway)
	var invalid_edge:=-1
	for i:int in range(1,route.size()):
		if not _edge(route[i-1],route[i]):
			invalid_edge=i
			break
	var approach:Array[Vector3i]=_approach(gateway) if gateway_valid else []
	var combined:Array[Vector3i]=approach.duplicate()
	if not combined.is_empty(): combined.pop_back()
	combined.append_array(route)
	var index:Dictionary={}
	for i:int in range(combined.size()):
		var cell:Vector3i=combined[i]
		if not index.has(cell): index[cell]=i
	var marker_failures:Array[String]=[]
	for marker:Dictionary in site.plan.encounters:
		if not _walkable(marker.position): marker_failures.append(str(marker.id))
	# Release the private generated occupancy; the manifest contains only
	# logical cells and diagnostics. The live worker still owns generation.
	sample_world=null
	return {"gateway":gateway,"gateway_valid":gateway_valid,"approach":approach,"route":combined,"index":index,"invalid_edge":invalid_edge,"marker_failures":marker_failures,"keep":site.plan.keep}

## Reserve the existing exterior route's capsule corridor, not the
## woodland above the entire underground descent.
static func approach_conflicts(access:Dictionary,at:Vector3,radius:float)->bool:
	if access.is_empty() or not access.get("gateway_valid",false) or int(access.get("invalid_edge",0))>=0 or not at.is_finite() or radius<0.0: return false
	var approach:Array=access.get("approach",[])
	if approach.is_empty(): return false
	var point:=Vector2(at.x,at.z)
	var clearance:=radius+0.55
	var previous:=Vector2(approach[0].x+0.5,approach[0].z+0.5)
	if point.distance_squared_to(previous)<clearance*clearance: return true
	for cell:Vector3i in approach:
		var next:=Vector2(cell.x+0.5,cell.z+0.5)
		var closest:=Geometry2D.get_closest_point_to_segment(point,previous,next) if previous!=next else next
		if point.distance_squared_to(closest)<clearance*clearance: return true
		previous=next
	return false

static func near_index(access:Dictionary,at:Vector3)->int:
	if access.is_empty() or not at.is_finite(): return -1
	var foot:=Vector3i(floori(at.x),floori(at.y+0.15),floori(at.z))
	var best:=-1
	var distance:=6.25
	for dz:int in range(-2,3):
		for dx:int in range(-2,3):
			for dy:int in [-1,0,1]:
				var p:=foot+Vector3i(dx,dy,dz)
				if not access.index.has(p) or absf(at.y-float(p.y))>0.75: continue
				var d:=at.distance_squared_to(Vector3(p)+Vector3(0.5,0,0.5))
				if d<distance:
					distance=d
					best=int(access.index[p])
	return best

static func prefetch(access:Dictionary,at:Vector3,limit:int=PREFETCH_CAP)->Dictionary:
	var desired:Dictionary={}
	if access.is_empty() or access.invalid_edge>=0 or not access.gateway_valid or limit<=0: return desired
	var index:=near_index(access,at)
	if index<0: return desired
	# Both directions, only one short stratum of the original route.
	# Caller preserves immediate/actor/owner pins and remaining capacity.
	for delta:int in range(LOOKAHEAD+1):
		for direction:int in [1,-1]:
			var i:int=index+delta*direction
			if i<0 or i>=access.route.size(): continue
			var p:Vector3i=access.route[i]
			var group:Dictionary={}
			for dy:int in [-1,0,1,2]:
				var section:=STORE.section_of(p+Vector3i.UP*dy)
				group[STORE.section_key(section.x,section.y,section.z)]=section
			var merged:=desired.duplicate()
			merged.merge(group)
			if merged.size()<=mini(limit,PREFETCH_CAP): desired=merged
	return desired
