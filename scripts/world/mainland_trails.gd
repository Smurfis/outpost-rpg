extends Node3D
## Incremental portal/camp routes over existing mainland heights. Roads are
## presentation only, never extra collision or a terrain/save material ID.
const PALETTE=preload("res://scripts/voxel/voxel_palette.gd")
const STORE=preload("res://scripts/world/voxel_section_store.gd")
const NAV=preload("res://scripts/world/voxel_section_navigation.gd")
const DATA=preload("res://scripts/world/expansion_terrain_data.gd")
const DIRS:Array[Vector2i]=[Vector2i.RIGHT,Vector2i.DOWN,Vector2i.LEFT,Vector2i.UP]
const MAX_REGIONS:int=16
const MAX_SEARCH:int=2400
const SPACING:int=64
var world
var regions:Dictionary={}
var region_order:Array[Vector2i]=[]
var roads:Dictionary={}
var job:Dictionary={}
var visuals:Dictionary={}
var visual_clock:float=0.0
var gate_footprints:Dictionary={}
var nav:=NAV.new()

func setup(owner)->void:
	world=owner
	name="MainlandTrails"
	world.stream.edit_published.connect(_edited)

# Only immutable site footprints influence generation. Live harvested
# trees, stream order and the player's current location must not reroll a road.
func _gate_blocked(p:Vector2i)->bool:
	var region:=Vector2i(p.x>>6,p.y>>6)
	if not gate_footprints.has(region):
		if gate_footprints.size()>=64: gate_footprints.clear()
		gate_footprints[region]=world.mainland_gate_site(region)
	var site:Vector3=gate_footprints[region]
	return site.is_finite() and Vector2(p.x+0.5-site.x,p.y+0.5-site.z).length()<3.0

func _height(p:Vector2i)->int:
	if not world.contains(p.x,p.y) or DATA.UNDERGROUND.intersects(p.x>>4,0,p.y>>4): return -99999
	if world.source.camp_overlaps(p.x,p.y,0) or _gate_blocked(p): return -99999
	var h:int=int(world.surface_y_at(p.x,p.y))
	if h<=DATA.SEA: return -99999
	return h

func _approach(site:Vector3,toward:Vector3,radius:int)->Vector2i:
	var center:=Vector2i(floori(site.x),floori(site.z))
	var direction:=Vector2(toward.x-site.x,toward.z-site.z)
	var options:Array[Vector2i]=DIRS.duplicate()
	if radius!=4:
		options.sort_custom(func(a:Vector2i,b:Vector2i)->bool: return Vector2(a).dot(direction)>Vector2(b).dot(direction))
	# Every connection to a portal uses the same canonical landing.
	# Different incoming trails therefore form a connected junction.
	for d:Vector2i in options:
		var p:=center+d*radius
		var h:int=_height(p)
		if h!=-99999 and absi(h-floori(site.y))<=1: return p
	return Vector2i.MAX

func _region_pairs(key:Vector2i)->Array:
	var pairs:Array=[]
	var gate:Vector3=world.mainland_gate_site(key)
	if not gate.is_finite(): return pairs
	for d:Vector2i in [Vector2i.RIGHT,Vector2i.DOWN]:
		var other:Vector3=world.mainland_gate_site(key+d)
		if not other.is_finite(): continue
		if Vector2(gate.x-other.x,gate.z-other.z).length()>90.0: continue
		var a:=_approach(gate,other,4)
		var b:=_approach(other,gate,4)
		if a!=Vector2i.MAX and b!=Vector2i.MAX and a!=b: pairs.append([a,b])
	# A camp belongs to the nearest portal region; approach its open
	# cardinal gate rather than paint a road through the timber palisade.
	var camp:Dictionary=world.source.camp_at(key.x*SPACING+32,key.y*SPACING+32)
	if not camp.is_empty():
		var c:Array=camp.cell
		var site:=Vector3(c[0]+0.5,c[1],c[2]+0.5)
		if Vector2(gate.x-site.x,gate.z-site.z).length()<=76.0:
			var nearest:=key
			var distance:float=gate.distance_squared_to(site)
			var camp_region:=Vector2i((floori(site.x/SPACING)>>1)*2,(floori(site.z/SPACING)>>1)*2)
			for dz:int in range(2):
				for dx:int in range(2):
					var candidate:=camp_region+Vector2i(dx,dz)
					var point:Vector3=world.mainland_gate_site(candidate)
					if point.is_finite() and point.distance_squared_to(site)<distance:
						distance=point.distance_squared_to(site)
						nearest=candidate
			if nearest==key:
				var a:=_approach(gate,site,4)
				var b:=_approach(site,gate,6)
				if a!=Vector2i.MAX and b!=Vector2i.MAX and a!=b: pairs.append([a,b])
	return pairs

func _start(key:Vector2i,pair:Array)->void:
	var a:Vector2i=pair[0]
	var b:Vector2i=pair[1]
	var lo:=Vector2i(mini(a.x,b.x)-10,mini(a.y,b.y)-10)
	var hi:=Vector2i(maxi(a.x,b.x)+11,maxi(a.y,b.y)+11)
	if hi.x-lo.x>112 or hi.y-lo.y>112: return
	job={"region":key,"goal":b,"bounds":Rect2i(lo,hi-lo),"frontier":{absi(a.x-b.x)+absi(a.y-b.y):[a]},"cost":{a:0},"previous":{a:a},"heights":{a:_height(a)},"closed":{}}

func _advance()->void:
	if job.is_empty(): return
	var deadline:int=Time.get_ticks_usec()+1800
	var goal:Vector2i=job.goal
	var count:int=0
	while not job.frontier.is_empty() and job.closed.size()<MAX_SEARCH and count<24 and Time.get_ticks_usec()<deadline:
		var score:int=job.frontier.keys().min()
		var bucket:Array=job.frontier[score]
		var p:Vector2i=bucket.pop_back()
		if bucket.is_empty(): job.frontier.erase(score)
		if job.closed.has(p): continue
		job.closed[p]=true
		count+=1
		if p==goal:
			var cells:Dictionary={}
			while true:
				cells[p]=job.heights[p]
				var prev:Vector2i=job.previous[p]
				if p==prev: break
				p=prev
			var region:Vector2i=job.region
			regions[region].roads.merge(cells,true)
			roads.merge(cells,true)
			job={}
			_invalidate_map(cells)
			return
		for d:Vector2i in DIRS:
			var q:=p+d
			if job.closed.has(q) or not job.bounds.has_point(q): continue
			if not job.heights.has(q):
				var h:int=_height(q)
				job.heights[q]=h
			var h:int=job.heights[q]
			if h==-99999 or absi(h-int(job.heights[p]))>1: continue
			var cost:int=int(job.cost[p])+1+absi(h-int(job.heights[p]))
			if job.cost.has(q) and int(job.cost[q])<=cost: continue
			job.cost[q]=cost
			job.previous[q]=p
			var priority:int=cost+absi(q.x-goal.x)+absi(q.y-goal.y)
			if not job.frontier.has(priority): job.frontier[priority]=[]
			job.frontier[priority].append(q)
	if job.frontier.is_empty() or job.closed.size()>=MAX_SEARCH: job={}

func _invalidate_map(cells:Dictionary)->void:
	if not is_instance_valid(world.game.map_service): return
	var chunks:Dictionary={}
	for p:Vector2i in cells:
		chunks[Vector2i(p.x>>4,p.y>>4)]=true
	for c:Vector2i in chunks:
		world.game.map_service.invalidate_terrain_region(Rect2i(c*16,Vector2i(16,16)))

func _forget_region(key:Vector2i)->void:
	var old:Dictionary=regions[key].roads
	regions.erase(key)
	roads.clear()
	for entry:Dictionary in regions.values(): roads.merge(entry.roads,true)
	_invalidate_map(old)

func _schedule(at:Vector3)->void:
	var center:=Vector2i(floori(at.x/SPACING),floori(at.z/SPACING))
	if not job.is_empty():
		var owner:Vector2i=job.region
		if maxi(absi(owner.x-center.x),absi(owner.y-center.y))>2: job={}
		else: return
	for d:Vector2i in [Vector2i.ZERO,Vector2i.LEFT,Vector2i.UP,Vector2i.RIGHT,Vector2i.DOWN,Vector2i(-1,-1),Vector2i(-1,1),Vector2i(1,-1),Vector2i(1,1)]:
		var key:=center+d
		if not regions.has(key):
			if region_order.size()>=MAX_REGIONS: _forget_region(region_order.pop_front())
			region_order.append(key)
			regions[key]={"pairs":_region_pairs(key),"roads":{}}
			return # One region discovery per tick.
		var pairs:Array=regions[key].pairs
		if not pairs.is_empty():
			_start(key,pairs.pop_front())
			return

func _valid_surface(p:Vector2i,h:int)->bool:
	var foot:=Vector3i(p.x,h,p.y)
	var store:STORE=world.stream.streamer.world.voxels
	for cell:Vector3i in [foot+Vector3i.DOWN,foot,foot+Vector3i.UP]:
		if not world.stream.is_physics_ready(STORE.section_of(cell)): return false
		if store.has_temporary(cell): return false
	if not nav.walkable(store,foot): return false
	var below:=foot+Vector3i.DOWN
	return store.voxel_at(below)==store.generated_at_xyz(below.x,below.y,below.z)

func is_road(x:int,z:int)->bool:
	var key:=Vector2i(x,z)
	if not roads.has(key): return false
	# Never paint a known destroyed or newly obstructed floor on the map.
	# Unloaded planned roads remain a map hint, not a collision promise.
	var foot:=Vector3i(x,int(roads[key]),z)
	var store:STORE=world.stream.streamer.world.voxels
	if not nav.loaded(store,foot) or not nav.loaded(store,foot+Vector3i.DOWN) or not nav.loaded(store,foot+Vector3i.UP): return true
	var below:=foot+Vector3i.DOWN
	return nav.walkable(store,foot) and store.voxel_at(below)==store.generated_at_xyz(below.x,below.y,below.z)

func conflicts(at:Vector3,radius:float)->bool:
	var p:=Vector2i(floori(at.x),floori(at.z))
	var reach:int=ceili(radius+0.8)
	for dz:int in range(-reach,reach+1):
		for dx:int in range(-reach,reach+1):
			var q:=p+Vector2i(dx,dz)
			if roads.has(q) and Vector2(q.x+0.5-at.x,q.y+0.5-at.z).length()<radius+0.65: return true
	return false

func _remove_visual(key:Vector2i)->void:
	if not visuals.has(key): return
	var node:MeshInstance3D=visuals[key].node
	node.hide()
	node.queue_free()
	visuals.erase(key)

func _edited(position:Vector3i,_material:int)->void:
	_remove_visual(Vector2i(position.x>>4,position.z>>4))
	var cell:=Vector2i(position.x,position.z)
	if roads.has(cell): _invalidate_map({cell:true})

func _sync_visuals(at:Vector3)->void:
	var groups:Dictionary={}
	var center:=Vector2i(floori(at.x)>>4,floori(at.z)>>4)
	for p:Vector2i in roads:
		var key:=Vector2i(p.x>>4,p.y>>4)
		if maxi(absi(key.x-center.x),absi(key.y-center.y))>2: continue
		var h:int=roads[p]
		if not _valid_surface(p,h): continue
		if not groups.has(key): groups[key]=[]
		groups[key].append(Vector3i(p.x,h,p.y))
	for key:Vector2i in visuals.keys():
		if not groups.has(key) or visuals[key].cells!=groups[key]: _remove_visual(key)
	for key:Vector2i in groups:
		if visuals.has(key): continue
		var st:=SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		for p:Vector3i in groups[key]:
			var x:float=p.x-key.x*16
			var z:float=p.z-key.y*16
			var y:float=p.y+0.012
			PALETTE.quad(st,Vector3(x,y,z),Vector3(x,y,z+1),Vector3(x+1,y,z+1),Vector3(x+1,y,z),5 if posmod(p.x*137+p.z*113,5)!=0 else 6)
		var mesh:MeshInstance3D=PALETTE.as_instance(st,"Trail_%d_%d"%[key.x,key.y])
		mesh.position=Vector3(key.x*16,0,key.y*16)
		mesh.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mesh)
		visuals[key]={"node":mesh,"cells":groups[key]}
		break # At most one mesh allocation per tick.

func tick(at:Vector3,delta:float,active:bool)->void:
	visible=active
	if not active:
		for key:Vector2i in visuals.keys(): _remove_visual(key)
		return
	_schedule(at)
	_advance()
	visual_clock+=delta
	if visual_clock>=0.20:
		visual_clock=0.0
		_sync_visuals(at)
