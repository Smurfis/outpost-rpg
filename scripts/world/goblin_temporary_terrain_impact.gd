extends RefCounted
## Reusable temporary surface damage transaction planner. No direct writes to
## permanent terrain journal. Owner provides an atomic temporary publication
## callback; it must validate every revision and actor clearance before success.
## All coordinates are exact voxel cells, world time is caller-owned monotonic.
const MAX_CELLS := 256
const MAX_IMPACT_CELLS := 32
const MAX_RECEIPTS := 512
var cells: Dictionary = {} # Vector3i -> original material/revision, expiry
var receipts: Dictionary = {}
var read_surface: Callable
var publish: Callable
var now := 0.0

## read_surface(x,z) -> {position:Vector3i, material:int, revision:int, eligible:bool}
## It MUST return the permanent/base surface even while temporarily removed.
## publish(rows) -> bool: synchronously commit all or none to temporary occupancy
## AND collision/mesh/navigation. A false result leaves every row unchanged.
## Each row includes expected base revision and original material. Removing uses
## temporary overlay; restoring clears the overlay, never writes base material.
## Async mainline streamer cannot use this callback directly until it has a
## completion-aware temporary transaction adapter.
func configure(reader: Callable, publisher: Callable) -> bool:
	if not cells.is_empty() or not reader.is_valid() or not publisher.is_valid(): return false
	read_surface = reader
	publish = publisher
	return true

func impact(id: String, at: Vector3, radius: float, depth: int, recovery: float) -> bool:
	if id.is_empty() or id.length()>256 or not at.is_finite() or not is_finite(radius) or not is_finite(recovery): return false
	if depth != 1 or radius<=0.0 or radius>3.0 or recovery<=0.0 or recovery>120.0: return false
	if not read_surface.is_valid() or not publish.is_valid() or receipts.has(id): return false
	# Fail closed when the deduplication budget is exhausted. The owner can
	# rotate a service only after all impacts and their retries have retired.
	if receipts.size()>=MAX_RECEIPTS: return false
	var staged := {}
	var rows: Array[Dictionary] = []
	for z in range(floori(at.z-radius),floori(at.z+radius)+1):
		for x in range(floori(at.x-radius),floori(at.x+radius)+1):
			if Vector2(x+0.5-at.x,z+0.5-at.z).length_squared()>radius*radius: continue
			var sample: Variant = read_surface.call(x,z)
			if not sample is Dictionary or not bool(sample.get("eligible",false)): continue
			if not sample.get("position") is Vector3i or not sample.get("material") is int or not sample.get("revision") is int: continue
			var p: Vector3i = sample.position
			if p.x!=x or p.z!=z or absf(float(p.y+1)-at.y)>1.25: continue
			var old: Dictionary = cells.get(p,{})
			if not old.is_empty():
				if old.revision!=sample.revision or old.material!=sample.material: continue
				var refreshed := old.duplicate()
				refreshed.expiry = maxf(float(old.expiry),now+recovery)
				staged[p] = refreshed
				continue
			if cells.size()+rows.size()>=MAX_CELLS or rows.size()>=MAX_IMPACT_CELLS: return false
			var record := {"material":sample.material,"revision":sample.revision,"expiry":now+recovery}
			staged[p] = record
			rows.append({"position":p,"material":sample.material,"revision":sample.revision,"remove":true})
	if staged.is_empty(): return false
	if not rows.is_empty() and not bool(publish.call(rows)): return false
	for p in staged: cells[p] = staged[p]
	receipts[id] = true
	return true

func tick(delta: float) -> void:
	if not is_finite(delta) or delta<0.0 or not publish.is_valid(): return
	now += delta
	var rows: Array[Dictionary] = []
	for p: Vector3i in cells:
		var record: Dictionary = cells[p]
		if float(record.expiry)>now: continue
		rows.append({"position":p,"material":record.material,"revision":record.revision,"remove":false})
		if rows.size()>=16: break
	if rows.is_empty(): return
	# Publisher rejects restoration into actors and clears only the matching
	# temporary overlay; on a newer permanent edit it must reconcile against
	# current base occupancy, never resurrect stale material.
	if bool(publish.call(rows)):
		for row in rows: cells.erase(row.position)
