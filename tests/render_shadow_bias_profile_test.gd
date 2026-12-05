extends SceneTree
const CAMERA=preload("res://scripts/world/renderer_camera_budget.gd")
const DAY=preload("res://scripts/world/day_night_cycle.gd")
const GM=preload("res://scripts/debug/gm_commands.gd")
var failures:=0

class FakeGame extends Node:
	var day_night:Node

func _initialize()->void:
	call_deferred("_run")

func check(ok:bool,message:String)->void:
	if not ok:
		failures+=1
		push_error("SHADOW PROFILE: "+message)

func _run()->void:
	var game:=FakeGame.new()
	root.add_child(game)
	var day:=DAY.new()
	var sun:=DirectionalLight3D.new()
	game.add_child(sun)
	game.add_child(day)
	day.set_process(false)
	game.day_night=day
	var env:=Environment.new()
	day.configure(env,sun,null)
	sun.shadow_enabled=true
	var energy:=sun.light_energy
	var mode:=sun.directional_shadow_mode
	var distance:=sun.directional_shadow_max_distance
	var rotation:=sun.rotation_degrees
	check(GM._render_command(game,PackedStringArray([".render","bias","balanced"])).contains("0.15"),"Balanced command unavailable")
	check(is_equal_approx(sun.shadow_bias,0.15) and is_equal_approx(sun.shadow_normal_bias,2.5),"Balanced values incorrect")
	check(sun.shadow_enabled and sun.light_energy==energy and sun.directional_shadow_mode==mode and sun.directional_shadow_max_distance==distance and sun.rotation_degrees.is_equal_approx(rotation),"Bias changed original lighting policy")
	GM._render_command(game,PackedStringArray([".render","bias","invalid"]))
	check(is_equal_approx(sun.shadow_bias,0.15),"Invalid profile mutated bias")
	GM._render_command(game,PackedStringArray([".render","bias","normal"]))
	check(is_equal_approx(sun.shadow_bias,0.1) and is_equal_approx(sun.shadow_normal_bias,3.0),"Normal-only diagnostic incorrect")
	GM._render_command(game,PackedStringArray([".render","bias","default"]))
	check(is_equal_approx(sun.shadow_bias,0.1) and is_equal_approx(sun.shadow_normal_bias,2.0),"Default bias not restored")
	check(GM._render_command(game,PackedStringArray([".render","sun","freeze"])).contains("frozen"),"Sun freeze command unavailable")
	var frozen:=sun.rotation_degrees
	day.set_phase(0.52)
	check(sun.rotation_degrees.is_equal_approx(frozen) and is_equal_approx(day.phase,0.52),"Sun freeze stopped clock or changed shadow direction")
	day.continental_interior=true
	day.set_phase(0.55)
	check(sun.rotation_degrees.is_equal_approx(Vector3(-58,-30,0)),"Cave light override lost")
	day.continental_interior=false
	day.set_phase(0.56)
	check(sun.rotation_degrees.is_equal_approx(frozen),"Outdoor frozen direction lost after cave")
	GM._render_command(game,PackedStringArray([".render","sun","run"]))
	check(not day.diagnostic_freeze_sun and not sun.rotation_degrees.is_equal_approx(frozen),"Sun direction did not resume")
	print("SHADOW BIAS PROFILE: ",failures," failures")
	game.queue_free()
	await process_frame
	quit(0 if failures==0 else 1)
