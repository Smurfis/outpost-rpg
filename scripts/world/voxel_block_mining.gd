extends RefCounted
## Temporary per-cell damage memory; never writes terrain or inventory.
## Work is measured in tool-power seconds, with bounded inactive retention.
const CATALOG = preload("res://scripts/world/voxel_block_catalog.gd")
const RETENTION_SECONDS := 12.0
const MAX_DAMAGED := 128
var cell := Vector3i.ZERO
var material_id := 0
var work := 0.0
var clock := 0.0
var damaged := {}

static func hardness(id: int) -> float:
	return CATALOG.hardness(id)

func reset() -> void:
	# Release the active target, not its remembered damage.
	material_id = 0
	work = 0.0

func clear(target: Vector3i) -> void:
	damaged.erase(target)
	if target == cell:
		reset()

func tick(delta: float) -> void:
	clock += maxf(delta, 0.0)
	for target in damaged.keys():
		if float(damaged[target].expires) <= clock:
			clear(target)

func progress_at(target: Vector3i, id: int) -> float:
	var entry: Dictionary = damaged.get(target, {})
	if entry.is_empty():
		return 0.0
	if entry.id != id or float(entry.expires) <= clock:
		clear(target)
		return 0.0
	var required := hardness(id)
	return clampf(float(entry.work) / required, 0.0, 1.0) if required > 0.0 else 0.0

func _make_room() -> void:
	if damaged.size() < MAX_DAMAGED:
		return
	var oldest: Vector3i = damaged.keys()[0]
	for target in damaged:
		if float(damaged[target].expires) < float(damaged[oldest].expires):
			oldest = target
	clear(oldest)

func advance(target: Vector3i, id: int, power: float, delta: float) -> float:
	var required := hardness(id)
	if required <= 0.0 or power <= 0.0:
		clear(target)
		reset()
		return 0.0
	var prior := progress_at(target, id) * required
	cell = target
	material_id = id
	work = minf(required, prior + power * maxf(delta, 0.0))
	if work > 0.0:
		if not damaged.has(target):
			_make_room()
		damaged[target] = {"id": id, "work": work, "expires": clock + RETENTION_SECONDS}
	return work / required

static func stage(progress: float) -> int:
	return clampi(ceili(progress * 4.0), 0, 4)
