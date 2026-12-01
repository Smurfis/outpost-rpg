extends "res://scripts/world/voxel_rpg_enemy.gd"
## Native surface wolf using the existing Quaternius rig and shared combat.
## Never invoke the parent's pig/boar setup or its fallback.
func setup_wolf(game_ref:Node,hero_ref:CharacterBody3D,at:Vector3)->bool:
	game=game_ref
	hero=hero_ref
	position=at
	spawn_pos=at
	name="WildWolf"
	map_label="Wild wolf"
	kill_kind="wolf"
	max_hp=38.0
	hp=max_hp
	move_speed=3.3
	melee_damage=7.5
	aggro_radius=8.0
	attack_reach=1.65
	stop_distance=1.4
	remove_on_death=true
	collision_layer=2
	collision_mask=1
	var capsule:=CapsuleShape3D.new()
	capsule.radius=0.43
	capsule.height=1.25
	var shape:=CollisionShape3D.new()
	shape.shape=capsule
	shape.position.y=capsule.height*0.5
	add_child(shape)
	visual=Node3D.new()
	add_child(visual)
	avatar=VISUAL.new()
	visual.add_child(avatar)
	if not avatar.configure("wolf",0.78):
		collision_layer=0
		collision_mask=0
		set_physics_process(false)
		return false
	add_to_group("enemies")
	add_to_group("wild_wolves")
	add_to_group("map_creatures")
	return true

func set_render_awake(value:bool)->void:
	if is_instance_valid(avatar):
		avatar.visible=value
		if is_instance_valid(avatar.animator):
			avatar.animator.active=value

func _physics_process(delta:float)->void:
	if not alive:
		super._physics_process(delta)
		return
	if not is_instance_valid(hero) or not game.native_combat_ready():
		return
	var toward:Vector3=hero.global_position-global_position
	var step:=Vector3(toward.x,0,toward.z).normalized()*move_speed*delta+knockback_velocity*delta
	var next:=global_position+step
	# Surface wolves don't follow players underground or into protected
	# hub space. Pad the admission check by their physical radius.
	var blocked:bool=absf(toward.y)>4.0 or game._camp_occupies(Vector3i(hero.global_position.floor()))
	for dx:float in [-0.46,0.46]:
		for dz:float in [-0.46,0.46]:
			blocked=blocked or game._camp_occupies(Vector3i((next+Vector3(dx,0.1,dz)).floor()))
	if blocked:
		velocity=Vector3.ZERO
		knockback_velocity=Vector3.ZERO
		if is_instance_valid(avatar):
			avatar.play_motion(0.0)
		return
	super._physics_process(delta)
