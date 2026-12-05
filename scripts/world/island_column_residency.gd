extends RefCounted
## Phase 4B: ownership is durable per 48x48 area, residency is transient
## per complete 16x16 vertical column. No legacy restoration or save writes.
## CODEX REVIEW: keep the conservative full vertical span until measured
## surface/underground strata and swept-body proofs justify a smaller span.
const LEDGER=preload("res://scripts/world/island_ownership_ledger.gd")
const STORE=preload("res://scripts/world/voxel_section_store.gd")
const CLOSED:=0
const LOADING:=1
const OPENING:=2
const OPEN:=3
const CLOSING:=4
const SIZE:=16
const MAX_BUDGET:=32
var ledger:Dictionary={}
var columns:Dictionary={}
var budget:=MAX_BUDGET
var generation:=0

static func key(section:Vector3i)->String:
	return STORE.section_key(section.x,section.y,section.z)

static func column_of(section:Vector3i)->Vector2i:
	return Vector2i(section.x,section.z)

## Coverage comes from the existing natural + saved-edit enumerator after
## pages have been admitted. Validate all nine columns of each owned area,
## no holes, duplicates or foreign sections. No cap on *total* ownership.
func configure(record:Variant,coverage_by_area:Dictionary,limit:int=MAX_BUDGET)->bool:
	if not ledger.is_empty() or limit<1 or limit>MAX_BUDGET: return false
	var decoded:=LEDGER.decode(record)
	if decoded.is_empty() or coverage_by_area.size()!=decoded.areas.size(): return false
	var proposed:Dictionary={}
	for row:Array in decoded.areas:
		var area:=Rect2i(int(row[0]),int(row[1]),48,48)
		var sections:Variant=coverage_by_area.get(LEDGER.area_key(area))
		if not sections is Array or sections.is_empty(): return false
		var first:=Vector2i(area.position.x>>4,area.position.y>>4)
		var local:Dictionary={}
		for value:Variant in sections:
			if not value is Vector3i: return false
			var section:Vector3i=value
			var col:=column_of(section)
			if not Rect2i(first,Vector2i(3,3)).has_point(col): return false
			if not local.has(col): local[col]={}
			var k:=key(section)
			if local[col].has(k): return false
			local[col][k]=section
		if local.size()!=9: return false
		for col:Vector2i in local:
			var span:Dictionary=local[col]
			var low:=2147483647
			var high:=-2147483647
			for section:Vector3i in span.values():
				low=mini(low,section.y)
				high=maxi(high,section.y)
			if high-low+1!=span.size() or span.size()>limit: return false
			proposed[col]={"sections":span,"state":CLOSED,"frame":-1}
	ledger=decoded
	columns=proposed
	budget=limit
	return true

func pins()->Dictionary:
	var result:Dictionary={}
	for row:Dictionary in columns.values():
		if row.state!=CLOSED: result.merge(row.sections)
	return result

func _valid_sections(sections:Dictionary)->bool:
	for k:Variant in sections:
		var s:Variant=sections[k]
		if not s is Vector3i or k!=key(s): return false
	return true

## Plan mandatory columns first. An occupied floor, pending edit or swept
## motion target costs the COMPLETE owner column, not just the requested
## section. External non-owner reservations count against the same cap.
## No partial plan is returned when mandatory coverage cannot fit.
func plan(focus:Vector2i,heading:Vector2,required:Dictionary,external:Dictionary,radius:int=2)->Dictionary:
	if ledger.is_empty() or not heading.is_finite() or radius<0 or radius>4 or not _valid_sections(required) or not _valid_sections(external): return {}
	var selected:Dictionary={}
	var union:=external.duplicate()
	union.merge(required)
	for section:Vector3i in union.values():
		var col:=column_of(section)
		if columns.has(col):
			var row:Dictionary=columns[col]
			if not row.sections.has(key(section)): return {}
			selected[col]=true
	for col:Vector2i in selected: union.merge(columns[col].sections)
	if union.size()>budget: return {}
	var candidates:Array[Vector2i]=[]
	for col:Vector2i in columns:
		if not selected.has(col) and maxi(absi(col.x-focus.x),absi(col.y-focus.y))<=radius: candidates.append(col)
	# CODEX REVIEW: deterministic, low-cost priority. Tune prefetch and
	# hysteresis from actor movement traces; never remove mandatory pins.
	var direction:=heading.normalized()
	candidates.sort_custom(func(a:Vector2i,b:Vector2i)->bool:
		var da:=Vector2(a-focus)
		var db:=Vector2(b-focus)
		var pa:=da.length_squared()-direction.dot(da)*0.75
		var pb:=db.length_squared()-direction.dot(db)*0.75
		if not is_equal_approx(pa,pb): return pa<pb
		return a.x<b.x if a.x!=b.x else a.y<b.y)
	for col:Vector2i in candidates:
		var trial:=union.duplicate()
		trial.merge(columns[col].sections)
		if trial.size()>budget: continue
		union=trial
		selected[col]=true
	return {"columns":selected,"sections":union}

func state(col:Vector2i)->int:
	return int(columns.get(col,{}).get("state",CLOSED))

## Add a column's pins only if the CURRENT union fits, not just the final
## target plan. A closing column still consumes capacity until its barrier
## has synchronized. Existing actor/edit protections must be provided.
func begin_load(col:Vector2i,external:Dictionary,barrier_ready:Callable)->bool:
	if not columns.has(col) or state(col)!=CLOSED or not _valid_sections(external) or not barrier_ready.is_valid() or not barrier_ready.call(col): return false
	var union:=pins()
	union.merge(external)
	union.merge(columns[col].sections)
	if union.size()>budget: return false
	columns[col].state=LOADING
	generation+=1
	return true

func complete(col:Vector2i,topology:Callable,pages:Callable,ready:Callable)->bool:
	if not columns.has(col) or not topology.is_valid() or not pages.is_valid() or not ready.is_valid(): return false
	if not topology.call() or not pages.call(col): return false
	for section:Vector3i in columns[col].sections.values():
		if not ready.call(section): return false
	return true

## Remove the barrier only after the whole column is native and synchronized.
## Admission remains closed until the next physics frame and fresh checks.
func begin_open(col:Vector2i,frame:int,topology:Callable,pages:Callable,ready:Callable,remove_barrier:Callable)->bool:
	if state(col)!=LOADING or not remove_barrier.is_valid() or not complete(col,topology,pages,ready): return false
	if not remove_barrier.call(col): return false
	columns[col].state=OPENING
	columns[col].frame=frame
	return true

func finish_open(col:Vector2i,frame:int,topology:Callable,pages:Callable,ready:Callable,barrier_absent:Callable)->bool:
	if state(col)!=OPENING or frame<=int(columns[col].frame) or not barrier_absent.is_valid(): return false
	if not barrier_absent.call(col) or not complete(col,topology,pages,ready): return false
	columns[col].state=OPEN
	return true

## Close admission BEFORE installing any barrier. If installation fails,
## keep collision pins and the CLOSING state; retries are allowed.
func begin_close(col:Vector2i,frame:int,protected:Dictionary,actor_clear:Callable,install_barrier:Callable)->bool:
	if not columns.has(col) or state(col)==CLOSED or not _valid_sections(protected) or not actor_clear.is_valid() or not install_barrier.is_valid(): return false
	for k:String in columns[col].sections:
		if protected.has(k): return false
	if not actor_clear.call(col): return false
	columns[col].state=CLOSING
	columns[col].frame=frame
	return bool(install_barrier.call(col))

func finish_close(col:Vector2i,frame:int,protected:Dictionary,actor_clear:Callable,barrier_ready:Callable)->bool:
	if state(col)!=CLOSING or frame<=int(columns[col].frame) or not _valid_sections(protected) or not actor_clear.is_valid() or not barrier_ready.is_valid(): return false
	for k:String in columns[col].sections:
		if protected.has(k): return false
	if not actor_clear.call(col) or not barrier_ready.call(col): return false
	columns[col].state=CLOSED
	columns[col].frame=-1
	generation+=1
	return true

func cell_ready(cell:Vector3i,ready:Callable)->bool:
	var section:=STORE.section_of(cell)
	var col:=column_of(section)
	return state(col)==OPEN and columns[col].sections.has(key(section)) and ready.is_valid() and bool(ready.call(section))

func edit_halo_ready(cell:Vector3i,ready:Callable)->bool:
	for offset:Vector3i in [Vector3i.ZERO,Vector3i.UP,Vector3i.DOWN,Vector3i.LEFT,Vector3i.RIGHT,Vector3i.FORWARD,Vector3i.BACK]:
		if not cell_ready(cell+offset,ready): return false
	return true

## Conservative swept capsule AABB, including headroom and the floor.
## Every crossed owned column is considered, not just the endpoints.
## Return the mandatory logical sections for use by the streaming planner.
## Unowned travel remains the existing world's responsibility.
func swept_sections(at:Vector3,to:Vector3,radius:float,headroom:float=2.9)->Dictionary:
	if ledger.is_empty() or not at.is_finite() or not to.is_finite() or not is_finite(radius) or not is_finite(headroom) or radius<0.0 or radius>4.0 or headroom<0.0 or headroom>8.0: return {}
	if at.distance_to(to)>64.0: return {} # teleports use guarded arrival
	var low:=Vector3(minf(at.x,to.x)-radius,minf(at.y,to.y)-1.1,minf(at.z,to.z)-radius)
	var high:=Vector3(maxf(at.x,to.x)+radius,maxf(at.y,to.y)+headroom,maxf(at.z,to.z)+radius)
	var required:Dictionary={}
	# Avoid narrowing far-world coordinates into the bounded island grid.
	for col:Vector2i in columns:
		var x:=float(col.x*SIZE)
		var z:=float(col.y*SIZE)
		if high.x<x or low.x>=x+SIZE or high.z<z or low.z>=z+SIZE: continue
		# The original archipelago barriers are +/-128 high. Reject
		# movements outside this verified local envelope.
		if low.y< -128.0 or high.y>=128.0: return {}
		for sy:int in range(STORE.section_coord(floori(low.y)),STORE.section_coord(floori(high.y))+1):
			var section:=Vector3i(col.x,sy,col.y)
			var k:=key(section)
			if not columns[col].sections.has(k): return {}
			required[k]=section
	return {"sections":required}

func motion_ready(at:Vector3,to:Vector3,radius:float,ready:Callable,headroom:float=2.9)->bool:
	if not ready.is_valid(): return false
	var sweep:=swept_sections(at,to,radius,headroom)
	if sweep.is_empty(): return false
	var visited:Dictionary={}
	for section:Vector3i in sweep.sections.values():
		var col:=column_of(section)
		if visited.has(col): continue
		visited[col]=true
		if state(col)!=OPEN: return false
		for covered:Vector3i in columns[col].sections.values():
			if not ready.call(covered): return false
	return true
