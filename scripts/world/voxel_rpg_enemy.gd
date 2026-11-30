extends "res://scripts/enemy.gd"
## Reuse original boar actor and damage feedback, but admit movement/attacks
## only within the streamed native terrain. No legacy terrain collision.
func _physics_process(delta: float) -> void:
	if not is_instance_valid(hero) or not game.native_combat_ready():
		return
	if not alive:
		super._physics_process(delta)
		return
	if global_position.distance_to(hero.global_position) > 32.0:
		velocity = Vector3.ZERO
		return
	var toward: Vector3 = hero.global_position-global_position
	var motion := Vector3(toward.x,0,toward.z).normalized()*move_speed*delta
	if not game.native_actor_motion_ready(global_position+motion):
		velocity = Vector3.ZERO
		return
	if absf(toward.y)>2.0 or not game.native_melee_clear(global_position+Vector3.UP*0.55,hero.global_position,get_rid()):
		# Keep movement/animation, but never deliver a hit through a wall
		# or between stacked floors. Parent decrements cooldown by delta.
		cooldown = maxf(cooldown,delta+0.1)
	super._physics_process(delta)
