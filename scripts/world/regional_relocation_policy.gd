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
	var lo:Array=[int(section.x)*16,int(section.y)*16,int(section.z)*16]
	var hi:Array=[lo[0]+16,lo[1]+16,lo[2]+16]
	# Retained geometry, not just the section's origin, must fit.
	return LOGICAL.local_position(lo,origin).is_finite() and LOGICAL.local_position(hi,origin).is_finite()

static func position_fits(at:Vector3,origin:Array)->bool:
	if not at.is_finite(): return false
	var local:=LOGICAL.local_position([floori(at.x),floori(at.y),floori(at.z)],origin)
	if not local.is_finite(): return false
	local+=at-at.floor()
	return absf(local.x)<=LOGICAL.LOCAL_LIMIT and absf(local.y)<=LOGICAL.LOCAL_LIMIT and absf(local.z)<=LOGICAL.LOCAL_LIMIT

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

## Plan all incompatible visible sections before retiring any of them.
## An actor/protected section blocks the whole speculative retirement plan.
static func retirement_plan(visible:Dictionary,protected:Dictionary,origin:Array)->Dictionary:
	if not LOGICAL.valid_cell(origin) or LOGICAL.region_origin(origin)!=origin: return {}
	var retire:Array[Vector3i]=[]
	for key:Variant in visible:
		var section:Variant=visible[key]
		if not section is Vector3i or key!=STORE.section_key(section.x,section.y,section.z): return {}
		if section_fits(section,origin): continue
		if protected.has(key): return {}
		retire.append(section)
	return {"retire":retire}

## Distinguish the exact landing actor footprint from the wider prepared
## window. A floor snap may cross a vertical section boundary; neither the
## original request nor the population/actor/source pins can be displaced.
static func arrival_plan(source:Dictionary,requested:Dictionary,landing:Dictionary,population:Dictionary,other:Dictionary,limit:int)->Dictionary:
	var target:=combined(requested,landing,population,limit)
	if target.is_empty(): return {}
	var all:=combined(source,target.sections,other,limit)
	if all.is_empty(): return {}
	return {"sections":all.sections,"landing":landing.duplicate(),"population":population.duplicate()}
