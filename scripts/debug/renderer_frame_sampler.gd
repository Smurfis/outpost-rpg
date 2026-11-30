extends Node
## Opt-in bounded capture of real wall-clock process-frame intervals.
## No GPU timing claim, no per-frame sorting, no disk writes.
const CAPACITY := 16384
var samples := PackedFloat64Array()
var count := 0
var cursor := 0
var total := 0
var previous_usec := 0
var started_usec := 0
var stopped_usec := 0
var start_static_bytes := 0.0
var end_static_bytes := 0.0

func _ready() -> void:
	set_process(false)

func start_capture() -> void:
	samples.resize(CAPACITY)
	count=0
	cursor=0
	total=0
	previous_usec=0
	started_usec=Time.get_ticks_usec()
	stopped_usec=0
	start_static_bytes=Performance.get_monitor(Performance.MEMORY_STATIC)
	end_static_bytes=start_static_bytes
	set_process(true)

func _process(_delta: float) -> void:
	var now := Time.get_ticks_usec()
	if previous_usec>0:
		record_interval(float(now-previous_usec)/1000.0)
	previous_usec=now

func record_interval(ms: float) -> void:
	if ms<=0.0 or not is_finite(ms): return
	samples[cursor]=ms
	cursor=(cursor+1)%CAPACITY
	count=mini(count+1,CAPACITY)
	total+=1

func stop_capture() -> void:
	if not is_processing(): return
	stopped_usec=Time.get_ticks_usec()
	end_static_bytes=Performance.get_monitor(Performance.MEMORY_STATIC)
	set_process(false)

func stats() -> Dictionary:
	var elapsed := 0.0
	if started_usec>0:
		elapsed=float((Time.get_ticks_usec() if is_processing() else stopped_usec)-started_usec)/1000000.0
	var memory := Performance.get_monitor(Performance.MEMORY_STATIC) if is_processing() else end_static_bytes
	var out := {"samples":count,"total":total,"seconds":elapsed,"p50":0.0,"p95":0.0,"p99":0.0,"max":0.0,"over_33ms":0,"over_50ms":0,"static_mib_delta":(memory-start_static_bytes)/1048576.0}
	if count==0: return out
	var sorted := samples.slice(0,count)
	sorted.sort()
	for pair in [["p50",0.5],["p95",0.95],["p99",0.99]]:
		out[pair[0]]=sorted[ceili(count*float(pair[1]))-1]
	out.max=sorted[count-1]
	for ms in sorted:
		if ms>1000.0/30.0: out.over_33ms+=1
		if ms>50.0: out.over_50ms+=1
	return out

func report() -> String:
	var s := stats()
	return "BENCH %d/%d frames %.1fs | p50 %.2f p95 %.2f p99 %.2f max %.2f ms | >33.3ms %d >50ms %d | static memory delta %.2f MiB" % [s.samples,s.total,s.seconds,s.p50,s.p95,s.p99,s.max,s.over_33ms,s.over_50ms,s.static_mib_delta]
