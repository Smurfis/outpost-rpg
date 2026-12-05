extends RefCounted
## Pure preflight for a bounded restored-world relocation. Does not move
## actors, publish meshes or grant permission to retire a floor.
const LOGICAL=preload("res://scripts/world/logical_world_coordinates.gd")
const STORE=preload("res://scripts/world/voxel_section_store.gd")
const RETAIN:=1
const STAGE_HOME:=2
const LEGACY_DISTANT:=3
const REJECT:=0

static func section_fits(section:Vector3i,origin:Array)->bool:
	return LOGICAL.local_position([int(section.x)*16,int(section.y)*16,int(section.z)*16],origin).is_finite()

static func position_fits(at:Vector3,origin:Array)->bool:
	if not at.is_finite(): return false
	return LOGICAL.local_position([floori(at.x),floori(at.y),floori(at.z)],origin).is_finite()

## CODEX REVIEW: direct retention is possible only if the occupied
## footprint and actor position fit the target origin. Beyond that
## envelope, an owned-island source uses the verified original Outpost
## landing before closing its native window. The legacy far-mainland
## relocation remains a separate existing path, not a claim that both
## distant physics windows can be resident simultaneously.
static func classify(source:Vector3,origin:Array,sections:Dictionary,near_owner:bool)->int:
	if not source.is_finite() or not LOGICAL.valid_cell(origin): return REJECT
	var fits:=position_fits(source,origin)
	for key:Variant in sections:
		var section:Variant=sections[key]
		if not section is Vector3i or key!=STORE.section_key(section.x,section.y,section.z): return REJECT
		if not section_fits(section,origin): fits=false
	if fits: return RETAIN
	return STAGE_HOME if near_owner else LEGACY_DISTANT

## A target's complete column span and existing actor/edit reservations
## count against one cap. Shared keys are charged once, never twice.
static func combined(source:Dictionary,target:Dictionary,other:Dictionary,limit:int)->Dictionary:
	if limit<1: return {}
	var result:Dictionary={}
	for group:Dictionary in [source,target,other]:
		for key:Variant in group:
			var section:Variant=group[key]
			if not section is Vector3i or key!=STORE.section_key(section.x,section.y,section.z): return {}
			result[key]=section
	if result.size()>limit: return {}
	return {"sections":result}
