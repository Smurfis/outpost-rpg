extends Node3D
## Legacy guardian animation compatibility. Retains original encounter,
## affixes, rewards and mine renewal ownership, but uses the faction model.
const VISUAL=preload("res://scripts/world/goblin_city_visual.gd")
var animation: AnimationPlayer
var event_left:=0.0
var moving:=false

func configure() -> bool:
	var packed:=load(VISUAL.MODEL_DIR+"goblin-grunt.bbmodel") as PackedScene
	if packed==null: return false
	var model:=packed.instantiate()
	animation=VISUAL._find_player(model)
	if animation==null or not animation.has_animation("idle") or not animation.has_animation("walk") or not animation.has_animation("attack"):
		model.free()
		return false
	add_child(model)
	animation.play("idle")
	return true

func play_motion(speed: float) -> void:
	moving=speed>0.05
	if event_left>0.0: return
	var clip: String="walk" if moving else "idle"
	if animation.current_animation!=clip: animation.play(clip,0.1)

func play_event(event: String) -> void:
	if event=="Attack":
		animation.play("attack")
		event_left=animation.get_animation("attack").length
	elif event=="HitRecieve" and animation.has_animation("hit"):
		animation.play("hit")
		event_left=animation.get_animation("hit").length

func _process(delta: float) -> void:
	if not is_instance_valid(animation): return
	event_left=maxf(0.0,event_left-delta)
	if event_left==0.0: play_motion(1.0 if moving else 0.0)
