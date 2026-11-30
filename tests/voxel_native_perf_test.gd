extends SceneTree
const PERF=preload("res://scripts/debug/native_perf_sampler.gd")
func _initialize() -> void:
	var sampler:=PERF.new()
	var ok:=not sampler.sample(0.0)
	for i in range(100):
		sampler.sample(float(i+1)/1000.0)
	var stats:=sampler.summary()
	ok=ok and stats.n==100 and is_equal_approx(stats.p50,50.0) and is_equal_approx(stats.p95,95.0) and is_equal_approx(stats.p99,99.0)
	sampler.reset()
	for i in range(500):
		sampler.sample(0.016)
	stats=sampler.summary()
	ok=ok and stats.n==PERF.MAX_SAMPLES and is_equal_approx(stats.p95,16.0)
	sampler.reset()
	ok=ok and sampler.summary().n==0
	if not ok:
		push_error("VOXEL NATIVE PERF TEST FAILED")
		quit(1)
		return
	print("VOXEL NATIVE PERF TEST PASS")
	quit(0)
