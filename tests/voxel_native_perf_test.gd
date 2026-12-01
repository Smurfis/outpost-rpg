extends SceneTree
const PERF=preload("res://scripts/debug/native_perf_sampler.gd")
const LIGHTS=preload("res://scripts/debug/native_light_budget.gd")
func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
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
	ok=ok and _check_light_budget()
	if not ok:
		push_error("VOXEL NATIVE PERF TEST FAILED")
		quit(1)
		return
	print("VOXEL NATIVE PERF TEST PASS")
	quit(0)

func _check_light_budget() -> bool:
	var actor := Node3D.new()
	root.add_child(actor)
	var torch := Node3D.new()
	actor.add_child(torch)
	var fallback := OmniLight3D.new()
	fallback.shadow_enabled=true
	fallback.omni_range=8.0
	fallback.light_energy=1.8
	fallback.visible=false
	torch.add_child(fallback)
	var flame := Node3D.new()
	torch.add_child(flame)
	var effect_light := OmniLight3D.new()
	effect_light.shadow_enabled=true
	effect_light.omni_range=4.0
	flame.add_child(effect_light)
	var unrelated := DirectionalLight3D.new()
	unrelated.shadow_enabled=true
	actor.add_child(unrelated)
	var ok := LIGHTS.mode_from_args(PackedStringArray())=="default"
	ok=ok and LIGHTS.mode_from_args(PackedStringArray(["--native-torch-shadows=off"]))=="off"
	ok=ok and LIGHTS.mode_from_args(PackedStringArray(["--native-torch-shadows=invalid"]))=="default"
	ok=ok and LIGHTS.apply(torch,"default")==2 and fallback.shadow_enabled and effect_light.shadow_enabled
	ok=ok and LIGHTS.stats(torch).visible_shadow_lights==1
	ok=ok and LIGHTS.apply(torch,"off")==2 and not fallback.shadow_enabled and not effect_light.shadow_enabled
	ok=ok and unrelated.shadow_enabled and not fallback.visible and effect_light.visible
	ok=ok and is_equal_approx(fallback.omni_range,8.0) and is_equal_approx(fallback.light_energy,1.8) and is_equal_approx(effect_light.omni_range,4.0)
	ok=ok and LIGHTS.stats(torch).visible_lights==1 and LIGHTS.stats(torch).visible_shadow_lights==0
	torch.hide()
	ok=ok and LIGHTS.stats(torch).visible_lights==0
	actor.free()
	return ok
