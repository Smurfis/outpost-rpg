extends RefCounted
## Phase 5C: bounded dry excavation using the existing permanent edit store.
## These are policy bounds, NOT new generation, bedrock or save formats.
const STORE=preload("res://scripts/world/voxel_section_store.gd")
const MESHER=preload("res://scripts/world/voxel_section_mesher.gd")
const LEGACY_DEPTH:=6
const DRY_DEPTH:=24
const MAX_HEIGHT:=16
const Y_LIMIT:=128
const SEA:=-2

static func extended(cell:Vector3i,surface:int)->bool:
	return cell.y<surface-LEGACY_DEPTH

static func depth_allowed(cell:Vector3i,surface:int,enabled:bool,mainland:bool)->bool:
	if cell.y< -Y_LIMIT or cell.y>Y_LIMIT or cell.y>surface+MAX_HEIGHT: return false
	if not extended(cell,surface): return true
	# Until native water connectivity is accepted, every newly permitted
	# cell and its lower face must be above the existing sea plane.
	return enabled and mainland and cell.y>=SEA+2 and cell.y>=surface-DRY_DEPTH

static func halo(cell:Vector3i)->Dictionary:
	var sections:Dictionary={}
	for direction:Vector3i in [Vector3i.ZERO,Vector3i.LEFT,Vector3i.RIGHT,Vector3i.DOWN,Vector3i.UP,Vector3i.FORWARD,Vector3i.BACK]:
		var section:=STORE.section_of(cell+direction)
		sections[STORE.section_key(section.x,section.y,section.z)]=section
	return sections

## Permanent loaded occupancy only. A new tunnel must be opened from an
## existing air face, and construction must have a real adjacent support.
## Never treat an ungenerated neighbor as air or allow temporary crater air
## to authorize a permanent underground edit.
static func exposed(store:STORE,cell:Vector3i,material:int)->bool:
	if material<0 or material>7 or not store.temporary_air.is_empty(): return false
	for key:String in halo(cell):
		if not store.generated.has(key): return false
	var current:=store.voxel_at(cell)
	if (material==0 and current==0) or (material>0 and current!=0): return false
	for direction:Vector3i in MESHER.NORMALS:
		var neighbor:=store.voxel_at(cell+direction)
		if (material==0 and neighbor==STORE.AIR) or (material>0 and neighbor!=STORE.AIR): return true
	return false
