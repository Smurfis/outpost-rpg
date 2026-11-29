extends SceneTree

func _initialize() -> void:
	var failures := 0
	for i in 9:
		var a := Image.load_from_file(ProjectSettings.globalize_path("user://goblin-baseline-%d.png" % i))
		var b := Image.load_from_file(ProjectSettings.globalize_path("user://goblin-combined-%d.png" % i))
		if a == null or b == null or a.get_size() != b.get_size():
			push_error("Missing paired capture %d" % i)
			failures += 1
			continue
		var difference := 0.0
		var peak := 0.0
		var count := 0
		# Exclude the UI: compare the model and surrounding rendered background.
		for y in range(180,a.get_height()):
			for x in range(300,a.get_width()):
				var p := a.get_pixel(x,y)
				var q := b.get_pixel(x,y)
				var d: float = maxf(absf(p.r-q.r),maxf(absf(p.g-q.g),absf(p.b-q.b)))
				difference += d
				peak = maxf(peak,d)
				count += 1
		var mean := difference / float(count)
		print("GOBLIN IMAGE ",i," mean=",mean," peak=",peak)
		if mean > 0.005:
			push_error("Visual difference exceeds tolerance for model %d" % i)
			failures += 1
	print("GOBLIN CAPTURE COMPARISON: %d failures" % failures)
	quit(0 if failures == 0 else 1)
