extends RefCounted
## Admission is per physics frame, not per actor. A denied request must
## be retried by the caller; it is not an unreachable route.
const MAX_SEARCHES_PER_FRAME:=1
var frame:=-1
var used:=0
var accepted:=0
var deferred:=0
var total_us:=0
var max_us:=0
var visited:=0
var samples:=0
var cache_hits:=0

func request(now: int) -> bool:
	if frame!=now:
		frame=now
		used=0
	if used>=MAX_SEARCHES_PER_FRAME:
		deferred+=1
		return false
	used+=1
	accepted+=1
	return true

func record(microseconds:int,visits:int,reads:int,hits:int) -> void:
	total_us+=microseconds
	max_us=maxi(max_us,microseconds)
	visited+=visits
	samples+=reads
	cache_hits+=hits

func take_stats() -> Dictionary:
	var stats: Dictionary={"routes":accepted,"deferred":deferred,"total_ms":total_us/1000.0,"max_ms":max_us/1000.0,"visits":visited,"voxel_reads":samples,"cache_hits":cache_hits}
	accepted=0
	deferred=0
	total_us=0
	max_us=0
	visited=0
	samples=0
	cache_hits=0
	return stats
