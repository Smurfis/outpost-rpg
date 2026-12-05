extends RefCounted
## Bounded multi-area recovery scheduler. Pure state, no authority to swap
## geometry, retire legacy bodies, release barriers, or spend inventory.
## CODEX REVIEW: wire the adapter to the existing stream's real page,
## collider, topology and actor receipts after Phase 4A acceptance.
const LEDGER=preload("res://scripts/world/island_ownership_ledger.gd")
const STORE=preload("res://scripts/world/voxel_section_store.gd")
const SIZE:=LEDGER.SIZE
const SECTION_SIZE:=16
const BLOCKED:=0
const PREPARING:=1
const READY:=2
const RETIRING:=3
var ledger:Dictionary={}
var regions:Dictionary={}
var budget:int=32
var epoch:int=0

static func section_key(section:Vector3i)->String:
	return STORE.section_key(section.x,section.y,section.z)

func configure(record:Variant,max_visible:int)->bool:
	if not ledger.is_empty() or max_visible<1: return false
	var clean:=LEDGER.decode(record)
	if clean.is_empty(): return false
	ledger=clean
	budget=max_visible
	for row:Array in clean.areas:
		var area:=Rect2i(int(row[0]),int(row[1]),SIZE,SIZE)
		regions[LEDGER.area_key(area)]={"area":area,"state":BLOCKED,"sections":{},"epoch":0}
	return true

## Record a durable addition only after the checkpoint owner has returned
## success. Runtime state is never serialized; restart begins blocked.
func accept_durable_add(next:Variant)->bool:
	if not LEDGER.transition_valid(ledger,next): return false
	var clean:=LEDGER.decode(next)
	for row:Array in clean.areas:
		var area:=Rect2i(int(row[0]),int(row[1]),SIZE,SIZE)
		var key:=LEDGER.area_key(area)
		if not regions.has(key):
			regions[key]={"area":area,"state":BLOCKED,"sections":{},"epoch":0}
	ledger=clean
	return true

func _coverage(area:Rect2i,sections:Array)->Dictionary:
	var result:Dictionary={}
	var columns:Dictionary={}
	var low:int=2147483647
	var high:int=-2147483648
	var first:=Vector2i(area.position.x/SECTION_SIZE,area.position.y/SECTION_SIZE)
	if sections.is_empty() or sections.size()>budget: return {}
	for value:Variant in sections:
		if not value is Vector3i: return {}
		var section:Vector3i=value
		if section.x<first.x or section.x>=first.x+3 or section.z<first.y or section.z>=first.y+3: return {}
		var key:=section_key(section)
		if result.has(key): return {}
		result[key]=section
		columns[Vector2i(section.x,section.z)]=true
		low=mini(low,section.y)
		high=maxi(high,section.y)
	# Nine full columns with exactly the same contiguous vertical interval.
	# Caller computes low/high from natural terrain AND admitted saved edits.
	if columns.size()!=9 or (high-low+1)*9!=result.size(): return {}
	return result

func reserved_sections()->Dictionary:
	var keep:Dictionary={}
	for region:Dictionary in regions.values():
		if region.state!=BLOCKED: keep.merge(region.sections)
	return keep

## Admission is all-or-nothing, accounting for distinct actor/other stream
## reservations as well as every preparing/ready/retiring region.
## No automatic eviction of a ready region to satisfy a new request.
func begin(area:Rect2i,sections:Array,external_pins:Dictionary)->int:
	var key:=LEDGER.area_key(area)
	var row:Dictionary=regions.get(key,{})
	if row.is_empty() or row.area!=area or row.state!=BLOCKED: return -1
	var coverage:=_coverage(area,sections)
	if coverage.is_empty(): return -1
	var union:=reserved_sections()
	for k:Variant in external_pins:
		var section:Variant=external_pins[k]
		if not section is Vector3i or k!=section_key(section): return -1
		union[k]=section
	union.merge(coverage)
	if union.size()>budget: return -1
	epoch+=1
	row.state=PREPARING
	row.epoch=epoch
	row.sections=coverage
	return epoch

## CODEX REVIEW: callbacks must perform real current-world checks, not
## caller-supplied booleans cached from an earlier frame. A barrier is
## removed by the adapter only if this returns true in the same physics
## boundary; if removal fails, keep admission closed and cancel preparation.
func can_release(area:Rect2i,ticket:int,topology_current:Callable,pages_current:Callable,actor_safe:Callable,section_ready:Callable)->bool:
	var row:Dictionary=regions.get(LEDGER.area_key(area),{})
	if row.is_empty() or row.area!=area or row.epoch!=ticket or row.state!=PREPARING: return false
	for check:Callable in [topology_current,pages_current,actor_safe,section_ready]:
		if not check.is_valid(): return false
	if not topology_current.call() or not pages_current.call(area) or not actor_safe.call(area): return false
	for section:Vector3i in row.sections.values():
		if not section_ready.call(section): return false
	return true

## Invoke the actual barrier removal at the same guarded boundary. The
## adapter must keep/reinstall the barrier if removal fails; the region
## remains non-admissible until a successful callback. No await allowed.
func mark_released(area:Rect2i,ticket:int,topology_current:Callable,pages_current:Callable,actor_safe:Callable,section_ready:Callable,release_barrier:Callable)->bool:
	if not release_barrier.is_valid() or not can_release(area,ticket,topology_current,pages_current,actor_safe,section_ready): return false
	if not release_barrier.call(area): return false
	regions[LEDGER.area_key(area)].state=READY
	return true

func cancel_preparation(area:Rect2i,ticket:int)->bool:
	var row:Dictionary=regions.get(LEDGER.area_key(area),{})
	if row.is_empty() or row.area!=area or row.epoch!=ticket or row.state!=PREPARING: return false
	row.state=BLOCKED
	row.sections={}
	return true

## Block movement first; release pins only AFTER the barrier has actually
## been restored and actor clearance checked at the coordinated boundary.
func begin_retirement(area:Rect2i,actor_safe:Callable)->bool:
	var row:Dictionary=regions.get(LEDGER.area_key(area),{})
	if row.is_empty() or row.area!=area or row.state!=READY or not actor_safe.is_valid() or not actor_safe.call(area): return false
	row.state=RETIRING
	return true

func finish_retirement(area:Rect2i,barrier_current:Callable,actor_safe:Callable)->bool:
	var row:Dictionary=regions.get(LEDGER.area_key(area),{})
	if row.is_empty() or row.area!=area or row.state!=RETIRING or not barrier_current.is_valid() or not actor_safe.is_valid(): return false
	if not barrier_current.call(area) or not actor_safe.call(area): return false
	row.state=BLOCKED
	row.sections={}
	return true

func ready_at(cell:Vector3i,section_ready:Callable)->bool:
	if not section_ready.is_valid(): return false
	for row:Dictionary in regions.values():
		if row.area.has_point(Vector2i(cell.x,cell.z)):
			var section:=STORE.section_of(cell)
			return row.state==READY and row.sections.has(section_key(section)) and section_ready.call(section)
	return false

## Seam edits require *all* seven cells to be covered by ready native
## ownership, including vertical neighbours; no legacy/native mixed seam.
## Existing reach, occupancy, cave/water, prop, castle, inventory and
## commit-time guards must still be applied by the gameplay adapter.
func edit_halo_ready(cell:Vector3i,section_ready:Callable)->bool:
	for offset:Vector3i in [Vector3i.ZERO,Vector3i.UP,Vector3i.DOWN,Vector3i.LEFT,Vector3i.RIGHT,Vector3i.FORWARD,Vector3i.BACK]:
		if not ready_at(cell+offset,section_ready): return false
	return true
