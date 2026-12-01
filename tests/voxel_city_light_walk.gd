extends "res://scripts/debug/outpost_city_voxel_playtest.gd"
## Paired graphical route. Enable --native-touch and use isolated user data.
## Only the initial placement uses a checkpoint. All descent is player movement.
var slot := ""
var phase := "admit"
var clock_start := 0
var last_frame := 0
var frames := PackedFloat64Array()
var settled_frames := 0

func _database_filename() -> String:
	return "light_walk_" + slot + ".sqlite"

func _journal_folder() -> String:
	return "user://voxel_tools_lab/light_walk_" + slot

func _ready() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--walk-slot="):
			slot = arg.get_slice("=",1)
	if not slot.is_valid_identifier() or not touch_enabled or DirAccess.dir_exists_absolute(_journal_folder()):
		push_error("Light walk requires --native-touch and a fresh --walk-slot=<identifier>")
		get_tree().quit(1)
		return
	clock_start = Time.get_ticks_msec()
	super._ready()

func _physics_process(delta: float) -> void:
	super._physics_process(delta)
	if failed or Time.get_ticks_msec()-clock_start > 90000:
		push_error("Light walk failed in %s at %s: %s" % [phase,player.position,notice])
		get_tree().quit(1)
		return
	if not active or saving:
		return
	if phase == "admit":
		var column: Vector2i = city_snapshot.approach[CITY_PLAN.ENTRY_X]
		var start := Vector3(CITY_PLAN.ENTRY_X+0.5,column.x+2,0.5)
		viewer.global_position = start
		if not native_actor_motion_ready(start):
			return
		var ray := PhysicsRayQueryParameters3D.create(start,start-Vector3.UP*3,1,[player.get_rid()])
		var hit := get_world_3d().direct_space_state.intersect_ray(ray)
		if hit.is_empty():
			return
		player.global_position = hit.position + Vector3.UP*0.8
		viewer.position = Vector3.ZERO
		phase = "warm"
	elif phase == "warm" and settled_frames >= 60:
		phase = "walk"
		last_frame = 0
	elif phase == "walk":
		# Project east onto the normal isometric movement axes.
		var right := Vector2(camera.global_basis.x.x,camera.global_basis.x.z).normalized()
		var back := Vector2(camera.global_basis.z.x,camera.global_basis.z.z).normalized()
		hud.touch_controls.movement = Vector2(right.x,back.x)
		if player.position.x >= CITY_PLAN.GATE_X + 0.5:
			hud.touch_controls.movement = Vector2.ZERO
			if not native_torch_on or not cut_active or absf(player.position.y-city_snapshot.gate_floor)>3.0:
				push_error("Gate reached without underground floor, cutaway and lit torch")
				get_tree().quit(1)
				return
			_report("descent")
			phase = "gate"
			settled_frames = 0

func _process(delta: float) -> void:
	super._process(delta)
	if phase == "warm" or phase == "gate":
		settled_frames += 1
	if phase != "walk" and (phase != "gate" or settled_frames < 60):
		return
	var now := Time.get_ticks_usec()
	if last_frame != 0:
		frames.append(float(now-last_frame)/1000.0)
	last_frame = now
	if phase == "gate" and frames.size() >= 120:
		_report("gate_idle")
		print("VOXEL CITY LIGHT WALK PASS")
		get_tree().quit(0)

func _report(segment: String) -> void:
	frames.sort()
	var vp := get_viewport()
	print("LIGHT WALK ",JSON.stringify({"segment":segment,"n":frames.size(),
		"p50_ms":perf_sampler.percentile(frames,0.5),"p95_ms":perf_sampler.percentile(frames,0.95),
		"p99_ms":perf_sampler.percentile(frames,0.99),"max_ms":frames[-1],
		"renderer":RenderingServer.get_current_rendering_method(),"feet":str(player.position),
		"torch":LIGHT_BUDGET.stats(actor.torch_mesh),"mode":torch_shadow_mode,
		"visible_draws":vp.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE,Viewport.RENDER_INFO_DRAW_CALLS_IN_FRAME),
		"shadow_draws":vp.get_render_info(Viewport.RENDER_INFO_TYPE_SHADOW,Viewport.RENDER_INFO_DRAW_CALLS_IN_FRAME)}))
	frames.clear()
	last_frame = 0
