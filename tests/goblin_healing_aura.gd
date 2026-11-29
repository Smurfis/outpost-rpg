extends SceneTree
const AURA = preload("res://scripts/world/goblin_healing_aura.gd")
class Actor extends CharacterBody3D:
	var alive := true
	var hp := 50.0
	var max_hp := 100.0
var failures := 0

func check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		push_error(message)

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var owner := Actor.new()
	root.add_child(owner)
	var aura := AURA.new()
	aura.setup(owner)
	owner.add_child(aura)
	var ally := Actor.new()
	ally.add_to_group("goblin_allies")
	root.add_child(ally)
	ally.position = Vector3(4,0,0)
	var hostile := Actor.new()
	root.add_child(hostile)
	var distant := Actor.new()
	distant.add_to_group("goblin_allies")
	root.add_child(distant)
	distant.position = Vector3(0,2,0)
	check(aura.pulse([owner,ally,hostile,distant],100)==1,"Only the nearby living ally should heal")
	check(is_equal_approx(ally.hp,55.0),"Pulse should heal 5% maximum health")
	check(aura.pulse([ally],100)==0 and ally.hp==55.0,"Same-step pulses must not stack")
	ally.hp = 99.0
	check(aura.pulse([ally],101)==1 and ally.hp==100.0,"Healing must clamp to maximum")
	ally.alive = false
	ally.hp = 0.0
	check(aura.pulse([ally],102)==0 and ally.hp==0.0,"Dead allies cannot be revived")
	owner.alive = false
	check(aura.pulse([distant],103)==0,"Dead drummer cannot heal")
	owner.queue_free()
	ally.queue_free()
	hostile.queue_free()
	distant.queue_free()
	await process_frame
	print("GOBLIN HEALING AURA RESULT: %d failures" % failures)
	quit(0 if failures==0 else 1)
