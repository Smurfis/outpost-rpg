extends SceneTree
const SAMPLER = preload("res://scripts/debug/renderer_frame_sampler.gd")
const GM = preload("res://scripts/debug/gm_commands.gd")
var failures := 0

func _initialize() -> void:
	call_deferred("_run")

func check(ok: bool, message: String) -> void:
	if not ok:
		failures+=1
		push_error(message)

func _run() -> void:
	var node := Node.new()
	root.add_child(node)
	var previous := OS.get_environment("OUTPOST_GM_MODE")
	var had_previous := OS.has_environment("OUTPOST_GM_MODE")
	OS.set_environment("OUTPOST_GM_MODE","1")
	check(GM.execute(node,".bench report").begins_with("No benchmark"),"Report without capture")
	check(GM.execute(node,".bench start").begins_with("Benchmark started"),"Start GM")
	var sampler := node.get_node("RendererFrameSampler") as SAMPLER
	check(sampler.is_processing(),"Capture not active")
	for i in range(1,101): sampler.record_interval(float(i))
	var stats := sampler.stats()
	check(stats.samples==100 and stats.p50==50.0 and stats.p95==95.0 and stats.p99==99.0 and stats.max==100.0,"Percentiles")
	check(stats.over_33ms==67 and stats.over_50ms==50,"Stutter counts")
	check(GM.execute(node,".bench stop").begins_with("BENCH") and not sampler.is_processing(),"Stop GM")
	check(GM.execute(node,".bench start").begins_with("Benchmark started") and sampler.count==0,"Restart reset")
	for i in SAMPLER.CAPACITY+1: sampler.record_interval(float(i+1))
	stats=sampler.stats()
	check(stats.samples==SAMPLER.CAPACITY and stats.total==SAMPLER.CAPACITY+1 and stats.max==float(SAMPLER.CAPACITY+1),"Ring bounds")
	check(GM.execute(node,".bench stop").begins_with("BENCH"),"Final report")
	OS.set_environment("OUTPOST_GM_MODE","0")
	check(GM.execute(node,".bench start").begins_with("GM mode disabled"),"GM gating")
	if had_previous: OS.set_environment("OUTPOST_GM_MODE",previous)
	else: OS.unset_environment("OUTPOST_GM_MODE")
	node.queue_free()
	await process_frame
	print("RENDERER BENCH RESULT: %d failures" % failures)
	quit(1 if failures else 0)
