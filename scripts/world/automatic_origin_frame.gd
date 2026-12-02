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
