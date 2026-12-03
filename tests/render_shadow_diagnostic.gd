extends SceneTree
const COMMANDS = preload("res://scripts/debug/gm_commands.gd")
const GAME = preload("res://scripts/game.gd")

class FakeGame:
	extends Node
	var enabled := true
	func set_shadow_diagnostic(value: bool) -> void:
		enabled = value

class FakeDay:
	extends Node
	var sunlight: DirectionalLight3D
	var interior_blend := 0.0

class FakeHero:
	extends Node3D
	var torch_light: OmniLight3D

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var fake := FakeGame.new()
	root.add_child(fake)
	if not COMMANDS._render_command(fake,PackedStringArray([".render","shadows","off"])).contains("off") or fake.enabled:
		_fail("Command did not disable shadows"); return
	COMMANDS._render_command(fake,PackedStringArray([".render","shadows","invalid"]))
	if fake.enabled:
		_fail("Invalid command changed state"); return
	if not COMMANDS._render_command(fake,PackedStringArray([".render","shadows","on"])).contains("on") or not fake.enabled:
		_fail("Command did not restore policy"); return
	var game := GAME.new()
	var day := FakeDay.new()
	var hero := FakeHero.new()
	day.sunlight=DirectionalLight3D.new()
	hero.torch_light=OmniLight3D.new()
	day.sunlight.light_energy=1.7
	hero.torch_light.light_energy=2.3
	game.day_night=day
	game.hero=hero
	game.shadow_light_budget=2
	game.set_shadow_diagnostic(false)
	for i in 3: game._update_shadow_budget()
	if day.sunlight.shadow_enabled or hero.torch_light.shadow_enabled or not is_equal_approx(day.sunlight.light_energy,1.7) or not is_equal_approx(hero.torch_light.light_energy,2.3):
		_fail("Budget re-enabled shadows or changed light energy"); return
	game.set_shadow_diagnostic(true)
	if not day.sunlight.shadow_enabled or not hero.torch_light.shadow_enabled:
		_fail("Normal budget was not restored"); return
	game.shadow_light_budget=0
	game.set_shadow_diagnostic(false)
	game.set_shadow_diagnostic(true)
	if day.sunlight.shadow_enabled or hero.torch_light.shadow_enabled:
		_fail("Restoring forced shadows beyond the normal budget"); return
	day.sunlight.free()
	hero.torch_light.free()
	day.free()
	hero.free()
	game.free()
	fake.queue_free()
	print("RENDER SHADOW DIAGNOSTIC PASS")
	quit(0)

func _fail(reason: String) -> void:
	push_error("RENDER SHADOW DIAGNOSTIC FAIL: "+reason)
	quit(1)
