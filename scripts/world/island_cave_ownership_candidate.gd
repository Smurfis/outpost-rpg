extends RefCounted
## Original cave preparation. No second generator, owner, save or collider.
## CODEX REVIEW: scoped debug acquisition consumes these receipts only at
## the guarded restart transaction; runtime population/water parity unverified.
const STORE=preload("res://scripts/world/voxel_section_store.gd")
const ISLAND=preload("res://scripts/world/fractal_archipelago_data.gd")
const MESHER=preload("res://scripts/world/voxel_section_mesher.gd")
const RES=preload("res://scripts/world/island_ownership_reservations.gd")
const SNAPSHOT=preload("res://scripts/world/island_section_snapshot.gd")
const NAV=preload("res://scripts/world/voxel_section_navigation.gd")
const NATIVE=preload("res://scripts/world/native_section_collision.gd")
const MARGIN:=3

## Require a natural cave; static stepped caves may share its footprint.
## A cave crossing the boundary is recorded, not silently closed. Its
## external air/support is checked against original generation halo.
static func describe(source,area:Rect2i,mine_footprint:Dictionary,binding:Dictionary,limit:int)->Dictionary:
	if source==null or area.size!=Vector2i(48,48) or posmod(area.position.x,48)!=0 or posmod(area.position.y,48)!=0 or limit<1: return {}
	if area.intersects(Rect2i(-96,-96,192,192)) or area.position.x< -384 or area.position.y< -384 or area.end.x>384 or area.end.y>384: return {}
	var caves:Dictionary=SNAPSHOT.capture_caves(source)
	if RES.topology_digest(caves).is_empty() or caves!=binding.get("caves",{}): return {}
	if source.caves.natural==null: return {}
	var padded:=area.grow(MARGIN)
	for cell:Variant in mine_footprint:
		if not cell is Vector2i or padded.has_point(cell): return {}
	var floors:Dictionary={}
	var seams:Dictionary={}
	var natural_count:=0
	var maximum:int=ISLAND.BEDROCK
	for z:int in range(area.position.y,area.end.y):
		for x:int in range(area.position.x,area.end.x):
			maximum=maxi(maximum,int(source.height_at(x,z)))
	for cell:Vector2i in caves.floors:
		if not padded.has_point(cell): continue
		# Static stepped caves can share the same candidate footprint.
		# Renewable mine columns are excluded by their real access
		# footprint above, not by the absence of a natural ceiling row.
		var floor_y:int=caves.floors[cell]
		var ceiling:int=source.caves.ceiling_at(cell.x,cell.y,floor_y)
		if floor_y<=ISLAND.BEDROCK or floor_y<=ISLAND.SEA_LEVEL+1 or ceiling<floor_y+2: return {}
		if not source.is_solid(cell.x,floor_y-1,cell.y) or source.is_solid(cell.x,floor_y,cell.y) or source.is_solid(cell.x,floor_y+1,cell.y): return {}
		if area.has_point(cell):
			floors[cell]=Vector2i(floor_y,ceiling)
			if caves.ceilings.has(cell): natural_count+=1
			maximum=maxi(maximum,maxi(floor_y,ceiling+1))
			for dir:Vector2i in NAV.DIRS:
				var next:=cell+dir
				if area.has_point(next) or not caves.floors.has(next): continue
				var next_floor:int=caves.floors[next]
				seams[next]=Vector2i(next_floor,source.caves.ceiling_at(next.x,next.y,next_floor))
	if natural_count==0: return {}
	var sections:Array[Vector3i]=[]
	for z:int in range(area.position.y>>4,area.end.y>>4):
		for x:int in range(area.position.x>>4,area.end.x>>4):
			for y:int in range(STORE.section_coord(ISLAND.BEDROCK),STORE.section_coord(maximum-1)+1):
				sections.append(Vector3i(x,y,z))
	if sections.is_empty() or sections.size()>limit: return {}
	return {"area":area,"floors":floors,"seams":seams,"sections":sections,"digest":RES.topology_digest(caves)}

## Compare actual generated cave occupancy (including the entire solid
## column and boundary apron) to the live source. Edited occupancy is
## preserved, but an unowned legacy cave has no edit overlay; reject any
## saved edits in its proposed footprint instead of hiding them in a swap.
static func occupancy_current(source,store:STORE,plan:Dictionary)->bool:
	if plan.is_empty() or RES.topology_digest(SNAPSHOT.capture_caves(source))!=plan.digest or not store.temporary_air.is_empty(): return false
	var area:Rect2i=plan.area
	for section:Vector3i in plan.sections:
		var key:=STORE.section_key(section.x,section.y,section.z)
		if not store.generated.has(key) or not store.edits.get(key,{}).is_empty(): return false
	# Also reject edited sections above or below the natural span.
	for key:String in store.edits:
		var parts:=key.split(":")
		if parts.size()!=3: return false
		if area.has_point(Vector2i(int(parts[0])*16,int(parts[2])*16)) and not store.edits[key].is_empty(): return false
	var check_columns:Dictionary=plan.floors.duplicate()
	check_columns.merge(plan.seams)
	for cell:Vector2i in check_columns:
		var span:Vector2i=check_columns[cell]
		for y:int in range(ISLAND.BEDROCK,maxi(int(source.height_at(cell.x,cell.y)),span.y+1)):
			var p:=Vector3i(cell.x,y,cell.y)
			if not store.generated.has(STORE.section_key_at(p.x,p.y,p.z)): return false
			var solid:bool=source.is_solid(p.x,p.y,p.z)
			if (store.generated_at(p)!=STORE.AIR)!=solid or (store.voxel_at(p)!=STORE.AIR)!=solid: return false
		if not NAV.new().walkable(store,Vector3i(cell.x,span.x,cell.y)): return false
	return true

## All off-tree nodes must be prepared by the real publisher from the
## current revision; native exact face validation must pass for every
## exposed section. Empty sections still carry owner identity.
static func prepared_current(stream,plan:Dictionary)->bool:
	if plan.is_empty() or not stream.owner_handoff_ready(): return false
	var handoff:Dictionary=stream.owner_handoff
	if handoff.sections.size()!=plan.sections.size() or handoff.prepared.size()!=plan.sections.size() or handoff.data.size()!=plan.sections.size(): return false
	var native:=NATIVE.new()
	var mesher:=MESHER.new()
	var store:STORE=stream.streamer.world.voxels
	for section:Vector3i in plan.sections:
		var key:=STORE.section_key(section.x,section.y,section.z)
		if handoff.sections.get(key)!=section: return false
		var item:Dictionary=handoff.prepared.get(key,{})
		var entry:Dictionary=handoff.data.get(key,{})
		if item.is_empty() or entry.is_empty() or item.revision!=stream.versions.get(key,-1) or entry.revision!=item.revision: return false
		var node:Node3D=item.node
		if not is_instance_valid(node) or node.is_inside_tree() or not node.get_meta("physical_island_atlas",false): return false
		var visual:=node.get_node_or_null("PhysicalVisual") as MeshInstance3D
		var bodies:=node.find_children("*","StaticBody3D",true,false)
		var generated:Dictionary=store.generated.get(key,{})
		if not generated.has("island_top_tiles") or entry.data.get("island_top_tiles")!=generated.island_top_tiles or entry.data.get("island_heights")!=generated.island_heights: return false
		var quads:Variant=entry.data.quads
		if quads.is_empty():
			if visual!=null or not bodies.is_empty(): return false
			continue
		if visual==null or visual.mesh==null or bodies.size()!=1 or not bodies[0].get_meta("voxel_tools_collision",false) or bodies[0].get_child_count()!=1: return false
		var collider:=bodies[0].get_child(0) as CollisionShape3D
		if collider==null or not collider.shape is ConcavePolygonShape3D or collider.disabled: return false
		# The exact native face proof must belong to the current center
		# and six-neighbor snapshot, not a stale prepared mesh.
		if entry.data.get("native_collision_snapshot")!=mesher._padded(store,section.x,section.y,section.z): return false
		if not native.exact_faces(collider.shape.get_faces(),quads): return false
	return true
