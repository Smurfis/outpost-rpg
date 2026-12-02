extends RefCounted
## Automatic frame coordinator for a managed physical stream. Caller owns
## all local roots and must supply them together, and gate its movement
## while tick() returns false. Logical gameplay data is never translated.
const LOGICAL=preload("res://scripts/world/logical_world_coordinates.gd")
var stream:Node
var actor:Node3D
var origin:Array=[]
var shifted_frame:int=-1

func configure(owner:Node,player:Node3D,initial:Array)->bool:
	if stream!=null or not is_instance_valid(owner) or not owner.initialized or not is_instance_valid(player): return false
	if not LOGICAL.valid_cell(initial) or LOGICAL.region_origin(initial)!=initial or owner.publisher.managed_origin!=initial: return false
	stream=owner
	actor=player
	origin=initial.duplicate()
	return true

func logical_cell_at(local:Vector3)->Array:
	return LOGICAL.logical_cell(local,origin)

func local_at(cell:Array)->Vector3:
	return LOGICAL.local_position(cell,origin)

func tick(anchors:Array[Node3D])->bool:
	if not is_instance_valid(stream) or not is_instance_valid(actor) or not anchors.has(actor): return false
	if Engine.get_physics_frames()<=shifted_frame: return false
	var cell:Array=logical_cell_at(actor.global_position)
	if cell.is_empty(): return false
	var next:Array=LOGICAL.region_origin(cell)
	if next==origin: return true
	# Hysteresis: do not thrash when the player walks back and forth at a
	# region seam. Rebase when a local coordinate leaves [-64,320).
	var local:Vector3=actor.global_position
	if local.x>=-64.0 and local.x<320.0 and local.z>=-64.0 and local.z<320.0: return true
	if not stream.rebase_publication(origin,next,anchors): return false
	origin=next
	shifted_frame=Engine.get_physics_frames()
	return false

# Build a bounded swept section footprint from LOCAL positions. Subtract/
# add the exact integer origin once; never cast a distant address to Vector3i.
func swept_sections(at:Vector3,target:Vector3,radius:float=0.40,headroom:float=2.9)->Array:
	if not at.is_finite() or not target.is_finite() or at.distance_to(target)>8.0 or radius<0.0 or radius>1.0 or headroom<0.0 or headroom>4.0: return []
	var lo:Vector3=at.min(target)-Vector3(radius,1.1,radius)
	var hi:Vector3=at.max(target)+Vector3(radius,headroom,radius)
	var a:Array=logical_cell_at(lo)
	var b:Array=logical_cell_at(hi)
	if a.is_empty() or b.is_empty(): return []
	var sections:Array=[]
	for z in range(a[2]>>4,(b[2]>>4)+1):
		for x in range(a[0]>>4,(b[0]>>4)+1):
			for y in range(a[1]>>4,(b[1]>>4)+1):
				sections.append([x,y,z])
	return sections

# For the owner of the managed stream: preserve the last admitted actor
# reservation until the entire proposed motion footprint is ready.
# Additional actors must contribute their footprints to the same union.
func admit_motion(at:Vector3,target:Vector3,other_actors:Array=[])->bool:
	if not is_instance_valid(stream) or Engine.get_physics_frames()<=shifted_frame: return false
	var desired:Array=swept_sections(at,target)
	if desired.is_empty(): return false
	for section in other_actors:
		if not section is Array or not stream._fits_origin(section,origin): return false
		if not desired.has(section): desired.append(section)
	if desired.size()>stream.MAX_VISIBLE: return false
	# Retire only unoccupied sections outside the new motion union. Old
	# actor reservations remain until physical admission succeeds.
	for key:String in stream.visible_sections.keys():
		var section:Array=stream._coords(stream.visible_sections[key])
		if not desired.has(section) and not stream.actor_sections.has(key):
			stream.hide_logical_section(section)
	var ready:bool=true
	for section:Array in desired:
		if not stream.show_logical_section(section,1000) or not stream.is_logical_physics_ready(section): ready=false
	return ready and stream.set_logical_actor_sections(desired)
