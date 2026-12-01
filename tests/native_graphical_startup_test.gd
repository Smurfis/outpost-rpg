extends SceneTree
## Unlike the headless backend fixtures, exercise the real renderer through
## title, adventure, loading, portal publication and sustained idle frames.
var start_ms:=0
var ready_ms:=0
var phase:=0
var frames:=0
var next_report:=0
var loader_captured:=false
var loader_capture_started:=false
func _initialize()->void:
	start_ms=Time.get_ticks_msec()
	call_deferred("_start")

func _start()->void:
	if DisplayServer.get_name()=="headless" or RenderingServer.get_current_rendering_method()!="gl_compatibility":
		_fail("Requires graphical GL Compatibility")
		return
	if change_scene_to_file("res://scenes/ui/native_outpost_title.tscn")!=OK:
		_fail("Title unavailable")

func _fail(reason:String)->void:
	push_error("NATIVE GRAPHICAL STARTUP FAIL: "+reason)
	quit(1)

func _process(_delta:float)->bool:
	var now:=Time.get_ticks_msec()
	if now-start_ms>180000:
		_fail("startup or dwell timeout, phase "+str(phase))
		return false
	if current_scene==null:
		return false
	if phase==0:
		if current_scene.name!="NativeOutpostTitle":
			_fail("Wrong title")
			return false
		current_scene._open_adventure_panel(false)
		phase=1
		next_report=now+1200
	elif phase==1 and now>=next_report:
		current_scene._launch_game(false)
		phase=2
	elif phase==2:
		if current_scene.name=="NativeOutpostLoading":
			if current_scene.painted_loading and not loader_capture_started:
				loader_capture_started=true
				_capture_loading.call_deferred()
			if current_scene._checkpoint.begins_with("ERROR:"):
				_fail(current_scene._checkpoint)
			return false
		if current_scene.name=="NativeOutpostTitle":
			return false
		if not loader_captured or not current_scene.active or current_scene.failed or current_scene.hub_portals.size()!=5:
			_fail("World revealed before readiness")
			return false
		ready_ms=now
		next_report=now
		phase=3
	elif phase==3:
		var world=current_scene
		if not world.active or world.failed or not is_instance_valid(world.hud) or not world.hud.visible:
			_fail("World failed after reveal")
			return false
		frames+=1
		if now>=next_report:
			next_report=now+5000
			print("NATIVE GL DWELL ms=",now-ready_ms," frames=",frames," fps=",Engine.get_frames_per_second()," draw_calls=",Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)," static_bytes=",Performance.get_monitor(Performance.MEMORY_STATIC)," video_bytes=",Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED))
		if now-ready_ms>=30000:
			if frames<60 or world.hub_portals.size()!=5:
				_fail("Insufficient rendered frames or missing portals")
				return false
			phase=4
			_capture.call_deferred()
	return false

func _capture()->void:
	await RenderingServer.frame_post_draw
	var image:=root.get_texture().get_image()
	if image==null or image.is_empty() or image.get_size().x<320:
		_fail("No rendered viewport image")
		return
	if image.save_png(OS.get_environment("OUTPOST_GL_EVIDENCE"))!=OK:
		_fail("Could not save screenshot")
		return
	print("NATIVE GRAPHICAL STARTUP PASS")
	quit(0)

func _capture_loading()->void:
	await RenderingServer.frame_post_draw
	var image:=root.get_texture().get_image()
	if image==null or image.is_empty():
		_fail("No loading-screen image")
		return
	var path:=OS.get_environment("OUTPOST_GL_EVIDENCE").get_base_dir()+"/native-loading.png"
	if image.save_png(path)!=OK:
		_fail("Could not capture loading screen")
		return
	loader_captured=true
	print("NATIVE LOADING FRAME CAPTURED")
