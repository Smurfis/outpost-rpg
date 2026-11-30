extends RefCounted
## Bounded frame-time telemetry. No file writes or sorting per frame.
const MAX_SAMPLES:=360
var samples:=PackedFloat64Array()
var cursor:=0
var used:=0
var elapsed:=0.0

func _init() -> void:
	samples.resize(MAX_SAMPLES)

func reset() -> void:
	cursor=0
	used=0
	elapsed=0.0

func sample(delta: float) -> bool:
	if delta<=0.0:
		return false
	samples[cursor]=delta*1000.0
	cursor=(cursor+1)%MAX_SAMPLES
	used=mini(MAX_SAMPLES,used+1)
	elapsed+=delta
	if elapsed>=2.0:
		elapsed=0.0
		return true
	return false

func percentile(sorted: PackedFloat64Array,p: float) -> float:
	if sorted.is_empty():
		return 0.0
	return sorted[clampi(ceili(p*sorted.size())-1,0,sorted.size()-1)]

func summary() -> Dictionary:
	var sorted:=samples.slice(0,used)
	sorted.sort()
	return {"n":used,"p50":percentile(sorted,0.50),"p95":percentile(sorted,0.95),"p99":percentile(sorted,0.99),"max":percentile(sorted,1.0)}
