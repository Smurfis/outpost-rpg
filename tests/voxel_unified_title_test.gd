extends SceneTree
var elapsed:=0.0
var launched:=false
func _initialize()->void:
	call_deferred("_start")
func _start()->void:
	if change_scene_to_file("res://scenes/ui/native_outpost_title.tscn")!=OK:
		quit(1)
func _process(delta:float)->bool:
	elapsed+=delta
	if elapsed>120.0:
		push_error("Unified title smoke timed out")
		quit(1)
		return false
	if current_scene==null:
		return false
	if not launched:
		launched=true
		current_scene.call("_launch_game",false)
		return false
	if current_scene.name=="NativeOutpostTitle":
		return false
	var world=current_scene
	if bool(world.get("failed")):
		push_error("Unified world failed")
		quit(1)
		return false
	if not bool(world.get("active")):
		return false
	if not bool(world.get("hub_enabled")) or not bool(world.get("water_enabled")) or world.get("native_water")==null or not is_instance_valid(world.get("native_water_surface")) or not is_instance_valid(world.get("city_population")):
		push_error("Unified world missing hub, water or city")
		quit(1)
		return false
	print("VOXEL UNIFIED TITLE TEST PASS")
	quit(0)
	return false
