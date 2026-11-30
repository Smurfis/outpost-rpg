extends RefCounted
## One active target; unfinished work is discarded on release or target change.
## Values are work units, not seconds. Tool power is work units per second.
const CATALOG = preload("res://scripts/world/voxel_block_catalog.gd")
var cell := Vector3i.ZERO
var material_id := 0
var work := 0.0

static func hardness(id: int) -> float:
	return CATALOG.hardness(id)

func reset() -> void:
	material_id = 0
	work = 0.0

func advance(target: Vector3i, id: int, power: float, delta: float) -> float:
	var required := hardness(id)
	if required <= 0.0 or power <= 0.0:
		reset()
		return 0.0
	if material_id != id or cell != target:
		cell = target
		material_id = id
		work = 0.0
	work = minf(required, work + power * maxf(delta, 0.0))
	return work / required
