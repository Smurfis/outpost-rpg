extends RefCounted
## Read-only, on-demand diagnostics. No extra render loop or device.

static func identity() -> String:
	if DisplayServer.get_name() == "headless":
		return "headless (no GPU)"
	return "%s / %s" % [RenderingServer.get_current_rendering_method(), RenderingServer.get_current_rendering_driver_name()]

static func frame_summary() -> String:
	var fps := float(Engine.get_frames_per_second())
	var frame := "%.2fms avg frame" % (1000.0 / fps) if fps > 0.0 else "avg frame unavailable"
	return "%s | %s | %d prim" % [identity(), frame, int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME))]

static func describe() -> String:
	var summary := frame_summary()
	if DisplayServer.get_name() == "headless":
		return summary
	var video_bytes := Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED)
	var memory_text := "%.1f MiB reported VRAM" % (video_bytes / 1048576.0) if video_bytes > 0.0 else "VRAM unavailable"
	return "%s | %s | API %s | %s" % [summary, RenderingServer.get_video_adapter_name(), RenderingServer.get_video_adapter_api_version(), memory_text]
