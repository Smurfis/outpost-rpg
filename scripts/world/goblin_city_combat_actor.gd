extends CharacterBody3D
## Physical Goblin actor. The world owner must supply one shared admission
## callback covering player and all active NPCs. No private section retention.
## No movement, targeting or healing before admission. Owner owns persistence.
const VISUAL = preload("res://scripts/world/goblin_city_visual.gd")
const AURA = preload("res://scripts/world/goblin_healing_aura.gd")
const DEFINITIONS := {
	"goblin-grunt": [32.0, 2.0, 1.7, 8.0, "melee"],
	"goblin-scout": [24.0, 2.5, 1.7, 6.0, "melee"],
	"goblin-archer": [26.0, 1.8, 9.0, 7.0, "arrow"],
	"goblin-shaman": [28.0, 1.6, 8.0, 8.0, "magic"],
	"goblin-drummer": [34.0, 1.5, 1.7, 5.0, "melee"],
	"goblin-bomber": [26.0, 1.8, 1.7, 6.0, "melee"], # temporary basic attack, bomb deferred
}
var spawn_id := ""
var model_id := ""
var hero: CharacterBody3D
var admission: Callable
var release_shot: Callable
var defeated: Callable
var route_provider: Callable
var home := Vector3.ZERO
var admitted := false
var alive := true
var hp := 32.0
var max_hp := 32.0
var move_speed := 2.0
var attack_reach := 1.7
var melee_damage := 8.0
var attack_kind := "melee"
var visual: Node3D
var animation: AnimationPlayer
var aura: Node3D
var cooldown := 0.0
var windup := -1.0
var route: Array[Vector3i] = []
var route_clock := 0.0
var death_left := 0.0
var target_point := Vector3.ZERO
var can_award := true
var map_label := "Goblin"
var map_disposition := "hostile"

## Configure BEFORE add_child. Position is parent-local, home is captured in
## _ready. No model fallback for combat: reject unsupported/missing assets.
func configure(marker: Dictionary, target: CharacterBody3D, admit: Callable, route_fn: Callable, shot_fn: Callable, death_fn: Callable = Callable()) -> bool:
	if is_inside_tree() or not is_instance_valid(target) or not admit.is_valid(): return false
	spawn_id = str(marker.get("id",""))
	model_id = VISUAL.model_for_role(str(marker.get("role","")))
	if spawn_id.is_empty() or not DEFINITIONS.has(model_id): return false
	var data: Array = DEFINITIONS[model_id]
	max_hp = float(data[0])
	hp = max_hp
	move_speed = float(data[1])
	attack_reach = float(data[2])
	melee_damage = float(data[3])
	attack_kind = str(data[4])
	if attack_kind != "melee" and not shot_fn.is_valid(): return false
	var packed := load(VISUAL.MODEL_DIR + model_id + ".bbmodel") as PackedScene
	if packed == null: return false
	var instance := packed.instantiate()
	if not instance is Node3D:
		instance.free()
		return false
	animation = VISUAL._find_player(instance)
	if animation == null or not animation.has_animation("idle") or not animation.has_animation("walk") or not animation.has_animation("attack"):
		instance.free()
		return false
	visual = instance
	add_child(visual)
	map_label = model_id.capitalize()
	hero = target
	admission = admit
	route_provider = route_fn
	release_shot = shot_fn
	defeated = death_fn
	collision_layer = 0
	collision_mask = 0
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.35
	capsule.height = 1.65
	var collider := CollisionShape3D.new()
	collider.shape = capsule
	collider.position.y = 0.825
	add_child(collider)
	visible = false
	return true

func _ready() -> void:
	home = global_position
	animation.play("idle")
	animation.pause()

## Called only by the authoritative owner during a physics tick.
## Owner must have registered the body and admitted its entire footprint.
func activate() -> bool:
	if admitted: return true
	if not alive or not admission.is_valid() or not bool(admission.call(self,Vector3.ZERO)): return false
	admitted = true
	collision_layer = 2
	collision_mask = 1
	visible = true
	add_to_group("enemies")
	add_to_group("goblin_allies")
	add_to_group("map_creatures")
	animation.play("idle")
	if model_id == "goblin-drummer":
		aura = AURA.new()
		aura.setup(self)
		add_child(aura)
	return true

func _physics_process(delta: float) -> void:
	if not admitted: return
	if not alive:
		death_left -= delta
		if death_left <= 0.0: visible = false
		return
	if not is_instance_valid(hero): return
	# No independent actor retention. If the owner cannot guarantee readiness,
	# pause all movement and combat (including an in-flight windup).
	if not bool(admission.call(self,Vector3.ZERO)):
		if is_instance_valid(aura):
			aura.set_physics_process(false)
			aura.visible = false
		velocity = Vector3.ZERO
		windup = -1.0
		_play("idle")
		return
	if is_instance_valid(aura):
		aura.set_physics_process(true)
		aura.visible = true
	cooldown = maxf(0.0,cooldown-delta)
	var offset := hero.global_position-global_position
	var distance := Vector2(offset.x,offset.z).length()
	var near := distance <= 12.0 and absf(offset.y) <= 2.0 and hero.global_position.distance_to(home) <= 18.0
	var clear := near and _can_see_hero()
	var within := clear and distance <= attack_reach and absf(offset.y) <= 1.25
	if windup >= 0.0:
		windup -= delta
		if windup <= 0.0:
			windup = -1.0
			if within:
				if attack_kind == "melee": hero.take_hit(melee_damage,global_position)
				else: release_shot.call(self,hero,attack_kind,melee_damage)
			cooldown = 1.7
		return
	if within and cooldown <= 0.0:
		_face(offset)
		animation.play("attack")
		# Tunable release timing, not an authored event; refine against clips.
		windup = 0.35
		return
	var goal := home
	if clear and not within: goal = hero.global_position
	var motion := Vector3.ZERO
	route_clock -= delta
	if route_provider.is_valid() and route_clock <= 0.0:
		route_clock = 0.5
		var candidate: Variant = route_provider.call(self,goal)
		route.clear()
		if candidate is Array:
			for cell in candidate:
				if cell is Vector3i: route.append(cell)
		if not route.is_empty():
			var first := route[0]
			if Vector2(first.x+0.5-global_position.x,first.z+0.5-global_position.z).length()<0.25: route.pop_front()
	if not within and not route.is_empty():
		var cell := route[0]
		var next := Vector3(cell.x+0.5,cell.y,cell.z+0.5)
		var direction := next-global_position
		direction.y = 0.0
		if direction.length() < 0.12:
			if absf(next.y-global_position.y) < 0.2: route.pop_front()
		else:
			motion = direction.limit_length(move_speed*delta)
	if not motion.is_zero_approx() and not bool(admission.call(self,motion)): motion = Vector3.ZERO
	velocity.x = motion.x/maxf(delta,0.001)
	velocity.z = motion.z/maxf(delta,0.001)
	velocity.y = -0.1 if is_on_floor() else velocity.y-18.0*delta
	move_and_slide()
	# Step-up intentionally left to owner-provided shared physical solver.
	if not motion.is_zero_approx():
		_face(motion)
		_play("walk")
	else: _play("idle")

func _can_see_hero() -> bool:
	var origin := global_position+Vector3.UP*0.9
	var end := hero.global_position+Vector3.UP*0.8
	var query := PhysicsRayQueryParameters3D.create(origin,end,1,[get_rid()])
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	return hit.is_empty() or hit.get("collider") == hero

func _face(direction: Vector3) -> void:
	if Vector2(direction.x,direction.z).length_squared()>0.0001:
		visual.rotation.y = atan2(-direction.x,-direction.z)

func _play(clip: String) -> void:
	if animation.current_animation != clip: animation.play(clip,0.1)

func receive_damage(amount: float, _recoil: bool = true) -> void:
	if not admitted or not alive or not is_finite(amount) or amount <= 0.0: return
	hp = maxf(0.0,hp-amount)
	if hp > 0.0: return
	alive = false
	windup = -1.0
	velocity = Vector3.ZERO
	collision_layer = 0
	collision_mask = 0
	remove_from_group("goblin_allies")
	if is_instance_valid(aura):
		aura.queue_free()
		aura = null
	death_left = 0.8
	if animation.has_animation("death"):
		animation.play("death")
		death_left = animation.get_animation("death").length
	if can_award:
		can_award = false
		if defeated.is_valid(): defeated.call(spawn_id)

func map_record() -> Dictionary:
	return {"id":spawn_id,"position":global_position,"category":"creature","label":map_label,"dimension":"overworld","disposition":map_disposition,"alive":alive,"visible_on_radar":admitted and visible}
