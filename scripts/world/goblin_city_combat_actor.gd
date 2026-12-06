extends CharacterBody3D
## Physical Goblin actor. The world owner must supply one shared admission
## callback covering player and all active NPCs. No private section retention.
## No movement, targeting or healing before admission. Owner owns persistence.
const RENDER_BATCH=preload("res://scripts/world/goblin_rigid_skin_batch.gd")
const VISUAL = preload("res://scripts/world/goblin_city_visual.gd")
const STEP = preload("res://scripts/world/voxel_step.gd")
const AURA = preload("res://scripts/world/goblin_healing_aura.gd")
const PIXEL_FEEDBACK = preload("res://scripts/vfx/pixel_feedback.gd")
const DEFINITIONS := {
	"goblin-grunt": [32.0, 2.0, 1.7, 8.0, "melee"],
	"goblin-scout": [24.0, 2.5, 1.7, 6.0, "melee"],
	"goblin-archer": [26.0, 1.8, 9.0, 7.0, "arrow"],
	"goblin-shaman": [28.0, 1.6, 8.0, 8.0, "magic"],
	"goblin-drummer": [34.0, 1.5, 1.7, 5.0, "melee"],
	"goblin-bomber": [26.0, 1.8, 6.0, 12.0, "bomb"],
	"wolf-rider": [48.0, 3.2, 2.0, 11.0, "melee"],
	"siege-cyclops": [180.0, 1.6, 3.0, 20.0, "melee"],
}
var spawn_id := ""
var model_id := ""
var hero: CharacterBody3D
var admission: Callable
var release_shot: Callable
var defeated: Callable
var route_provider: Callable
var route_edge_ready:Callable
var route_anchor:Vector3i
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
var render_batch: RENDER_BATCH
var aura: Node3D
var cooldown := 0.0
var windup := -1.0
var route: Array[Vector3i] = []
var route_clock := 0.0
var route_goal:=Vector3i(99999,99999,99999)
var route_age:=0.0
var death_left := 0.0
var target_point := Vector3.ZERO
var pending_attack := ""
var charge_left := 0.0
var charge_direction := Vector3.ZERO
var charge_hit := false
var special_cooldown := 0.0
var slam_next := true
var attack_serial := 0
var warning: MeshInstance3D
var attack_origin := Vector3.ZERO
var attack_direction := Vector3.ZERO
var attack_length := 0.0
var terrain_impact: Callable
var bomb_effect: Callable
var segment_ready: Callable
var body_radius := 0.35
var body_height := 1.65
var burn_left := 0.0
var burn_tick := 0.0
var can_award := true
var map_label := "Goblin"
var map_disposition := "hostile"

## Configure BEFORE add_child. Position is parent-local, home is captured in
## _ready. No model fallback for combat: reject unsupported/missing assets.
func configure(marker: Dictionary, target: CharacterBody3D, admit: Callable, route_fn: Callable, shot_fn: Callable, death_fn: Callable = Callable(), impact_fn: Callable = Callable(), ready_fn: Callable = Callable()) -> bool:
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
	if (attack_kind in ["arrow","magic"] or model_id == "siege-cyclops") and not shot_fn.is_valid(): return false
	terrain_impact = impact_fn
	segment_ready = ready_fn
	if model_id == "wolf-rider":
		body_radius = 0.65
		body_height = 2.0
	elif model_id == "siege-cyclops":
		body_radius = 0.9
		body_height = 3.6
	var packed := load(VISUAL.MODEL_DIR + model_id + ".bbmodel") as PackedScene
	if packed == null: return false
	var instance := packed.instantiate()
	if not instance is Node3D:
		instance.free()
		return false
	animation = VISUAL._find_player(instance)
	if animation == null or not animation.has_animation("idle") or not animation.has_animation("walk") or not animation.has_animation("attack_1" if model_id == "siege-cyclops" else "attack"):
		instance.free()
		return false
	if model_id == "siege-cyclops" and (not animation.has_animation("attack_2") or not animation.has_animation("special")):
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
	capsule.radius = body_radius
	capsule.height = body_height
	var collider := CollisionShape3D.new()
	collider.shape = capsule
	collider.position.y = body_height*0.5
	add_child(collider)
	visible = false
	return true

func _ready() -> void:
	home = global_position
	route_clock=float(posmod(spawn_id.hash(),900))/1000.0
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
	if OS.get_environment("OUTPOST_GOBLIN_BATCH")!="0":
		var candidate:=RENDER_BATCH.new()
		if candidate.configure(visual,model_id): render_batch=candidate
		else: candidate.free()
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
	if not is_instance_valid(hero):
		_cancel_attack()
		return
	# No independent actor retention. If the owner cannot guarantee readiness,
	# pause all movement and combat (including an in-flight windup).
	if not bool(admission.call(self,Vector3.ZERO)):
		if is_instance_valid(aura):
			aura.set_physics_process(false)
			aura.visible = false
		velocity = Vector3.ZERO
		_cancel_attack()
		_play("idle")
		return
	if is_instance_valid(aura):
		aura.set_physics_process(true)
		aura.visible = true
	if burn_left>0.0:
		burn_tick+=minf(delta,burn_left)
		burn_left=maxf(0.0,burn_left-delta)
		if burn_tick>=1.0:
			burn_tick-=1.0
			receive_damage(3.0,false)
			if not alive: return
	cooldown = maxf(0.0,cooldown-delta)
	special_cooldown = maxf(0.0,special_cooldown-delta)
	if charge_left > 0.0:
		_tick_charge(delta)
		return
	var offset := hero.global_position-global_position
	var distance := Vector2(offset.x,offset.z).length()
	var near := distance <= 12.0 and absf(offset.y) <= 2.0 and hero.global_position.distance_to(home) <= 18.0
	var clear := near and _can_see_hero()
	var within := clear and distance <= attack_reach and absf(offset.y) <= 1.25
	if windup >= 0.0:
		windup -= delta
		if windup <= 0.0:
			windup = -1.0
			_resolve_attack(within)
		return
	if clear and cooldown <= 0.0:
		if _begin_attack(offset, distance, within): return
	var goal := home
	if clear and not within: goal = hero.global_position
	var motion := Vector3.ZERO
	route_clock -= delta
	route_age+=delta
	var goal_cell:=Vector3i(floori(goal.x),floori(goal.y+0.15),floori(goal.z))
	if within or global_position.distance_to(goal)<0.30:
		route.clear()
	elif route_provider.is_valid() and route_clock <= 0.0 and (route.is_empty() or goal_cell!=route_goal or route_age>=3.0):
		route_clock = 1.1+float(posmod(spawn_id.hash(),500))/1000.0
		var candidate: Variant = route_provider.call(self,goal)
		if candidate is Array:
			route_goal=goal_cell
			route_age=0.0
			route.clear()
			route_anchor=Vector3i(floori(global_position.x),floori(global_position.y+0.15),floori(global_position.z))
			for cell in candidate:
				if cell is Vector3i: route.append(cell)
		else: route_clock=0.1
		if not route.is_empty():
			var first := route[0]
			if Vector2(first.x+0.5-global_position.x,first.z+0.5-global_position.z).length()<0.25 and absf(first.y-global_position.y)<0.2 and is_on_floor():
				route_anchor=first
				route.pop_front()
	if not route.is_empty() and route_edge_ready.is_valid() and not route_edge_ready.call(self,route_anchor,route[0]):
		# Do not chase stale steps while edited terrain is republished.
		route.clear()
		route_clock=0.0
	if not within and not route.is_empty():
		var cell := route[0]
		var next := Vector3(cell.x+0.5,cell.y,cell.z+0.5)
		var direction := next-global_position
		direction.y = 0.0
		if direction.length() < 0.12:
			if absf(next.y-global_position.y) < 0.2 and is_on_floor():
				route_anchor=cell
				route.pop_front()
		else:
			motion = direction.limit_length(move_speed*delta)
	if not motion.is_zero_approx() and not bool(admission.call(self,motion)): motion = Vector3.ZERO
	velocity.x = motion.x/maxf(delta,0.001)
	velocity.z = motion.z/maxf(delta,0.001)
	var grounded:=is_on_floor()
	velocity.y = -0.1 if grounded else velocity.y-18.0*delta
	if not bool(admission.call(self,velocity*delta)): velocity=Vector3.ZERO
	move_and_slide()
	if grounded and is_on_wall() and body_radius<=0.40 and not motion.is_zero_approx():
		if bool(admission.call(self,motion+motion.normalized()*0.48+Vector3.UP*1.11)):
			STEP.try_step(self,motion,1.05)
	if not motion.is_zero_approx():
		_face(motion)
		_play("walk")
	else: _play("idle")

func _can_see_hero() -> bool:
	var origin := global_position+Vector3.UP*(body_height*0.55)
	var end := hero.global_position+Vector3.UP*0.8
	var query := PhysicsRayQueryParameters3D.create(origin,end,1,[get_rid()])
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	return hit.is_empty() or hit.get("collider") == hero

func _face(direction: Vector3) -> void:
	if Vector2(direction.x,direction.z).length_squared()>0.0001:
		visual.rotation.y = atan2(-direction.x,-direction.z)

func _play(clip: String) -> void:
	if animation.current_animation != clip: animation.play(clip,0.1)

func ignite(seconds: float=4.0) -> void:
	if admitted and alive and is_finite(seconds): burn_left=maxf(burn_left,clampf(seconds,0.0,12.0))

func receive_damage(amount: float, _recoil: bool = true) -> void:
	if not admitted or not alive or not is_finite(amount) or amount <= 0.0: return
	var dealt:=minf(hp,amount)
	hp = maxf(0.0,hp-amount)
	PIXEL_FEEDBACK.emit_feedback(get_parent() as Node3D,global_position+Vector3.UP*body_height*0.8,dealt,Color("#ffcd79"),hp<=0.0,hp<=0.0)
	if hp > 0.0: return
	alive = false
	_cancel_attack()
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

func melee_visible() -> bool:
	return absf(hero.global_position.y-global_position.y)<1.7 and _can_see_hero()

func map_record() -> Dictionary:
	return {"id":spawn_id,"position":global_position,"category":"creature","label":map_label,"dimension":"overworld","disposition":map_disposition,"alive":alive,"visible_on_radar":admitted and visible}

# Fixed target telegraphs. All timings and dimensions are provisional.
func _begin_attack(offset: Vector3, distance: float, within: bool) -> bool:
	var kind := attack_kind
	var clip := "attack"
	var delay := 0.35
	var center := hero.global_position
	var forward := Vector3(offset.x,0,offset.z).normalized()
	if model_id == "wolf-rider" and special_cooldown <= 0.0 and distance >= 3.0 and distance <= 7.0 and absf(offset.y)<=0.7:
		kind = "charge"
		clip = "howl" if animation.has_animation("howl") else "attack"
		delay = 0.65
		charge_direction = forward
		center = global_position + forward*3.0
		if not _show_warning(center,0.8,6.0,forward): return false
	elif model_id == "siege-cyclops":
		if within:
			kind = "slam" if slam_next else "kick"
			clip = "attack_1" if slam_next else "attack_2"
			delay = 0.8 if slam_next else 0.45
			if kind == "slam":
				center = global_position+forward*1.8
				center.y = hero.global_position.y
				if not _show_warning(center,2.0): return false
			else:
				if not _show_warning(global_position+forward*1.5,0.4,3.0,forward): return false
			slam_next = not slam_next
		elif special_cooldown<=0.0 and distance<=11.0 and absf(offset.y)<=1.25:
			kind = "boulder"
			clip = "special"
			delay = 1.0
			if not _show_warning(center,3.0): return false
		else: return false
	elif not within: return false
	elif kind == "bomb":
		delay = 0.95
		if not _show_warning(center,2.0): return false
	else:
		# A thin red line for ordinary directional attacks, as in the old
		# goblin warning. Melee is still range/LOS checked at release.
		if not _show_warning(global_position+forward*distance*0.5,0.14,maxf(distance,0.25),forward): return false
	_face(offset)
	pending_attack = kind
	attack_origin = global_position
	attack_direction = forward
	attack_length = maxf(distance,0.25)
	target_point = center
	attack_serial += 1
	animation.play(clip)
	windup = delay
	return true

func _show_warning(center: Vector3, radius: float, length: float = 0.0, direction: Vector3 = Vector3.FORWARD) -> bool:
	if segment_ready.is_valid() and not bool(segment_ready.call(global_position+Vector3.UP*0.5,center+Vector3.UP*0.5)): return false
	_clear_warning()
	warning = MeshInstance3D.new()
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(1.0,0.15,0.08,0.40)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	if length > 0.0:
		var box := BoxMesh.new()
		box.size = Vector3(radius*2.0,0.025,length)
		warning.mesh = box
	else:
		var disk := CylinderMesh.new()
		disk.top_radius = radius
		disk.bottom_radius = radius
		disk.height = 0.025
		warning.mesh = disk
	warning.material_override = mat
	warning.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(warning)
	warning.top_level = true
	warning.global_position = center+Vector3.UP*0.045
	if length > 0.0: warning.rotation.y = atan2(-direction.x,-direction.z)
	return true

func _clear_warning() -> void:
	if is_instance_valid(warning):
		warning.visible = false
		warning.queue_free()
	warning = null

func _cancel_attack() -> void:
	windup = -1.0
	pending_attack = ""
	charge_left = 0.0
	_clear_warning()

func _resolve_attack(within: bool) -> void:
	var kind := pending_attack
	pending_attack = ""
	_clear_warning()
	cooldown = 1.7
	match kind:
		"bomb","slam":
			if _ground_hit(target_point,2.0):
				if kind == "bomb": _fire_effect(target_point)
				if kind == "slam":
					PIXEL_FEEDBACK.emit_feedback(get_parent() as Node3D,target_point+Vector3.UP*0.2,0.0,Color("#ac896b"),false)
				if kind == "slam" and terrain_impact.is_valid():
					terrain_impact.call(_impact_id(),target_point,2.0,1,20.0)
			cooldown = 3.0
		"boulder":
			if not segment_ready.is_valid() or bool(segment_ready.call(global_position+Vector3.UP,target_point+Vector3.UP)):
				release_shot.call(self,hero,"boulder",melee_damage,target_point,_impact_id())
			special_cooldown = 6.0
			cooldown = 2.5
		"charge":
			charge_left = 6.0
			charge_hit = false
			special_cooldown = 6.0
			_play("run" if animation.has_animation("run") else "walk")
		"melee","kick":
			if within and _in_warned_line(): hero.take_hit(melee_damage,global_position)
		"arrow","magic":
			if segment_ready.is_valid() and not bool(segment_ready.call(global_position+Vector3.UP*0.9,target_point+Vector3.UP*0.8)): return
			release_shot.call(self,hero,kind,melee_damage,target_point)

func _impact_id() -> String:
	return "%s:%d:%d" % [spawn_id,get_instance_id(),attack_serial]

func _ground_hit(center: Vector3,radius: float) -> bool:
	if segment_ready.is_valid() and not bool(segment_ready.call(center+Vector3.UP*0.2,center-Vector3.UP*0.2)): return false
	var offset := hero.global_position-center
	if absf(offset.y)<=1.25 and Vector2(offset.x,offset.z).length()<=radius:
		if not segment_ready.is_valid() or bool(segment_ready.call(center+Vector3.UP*0.6,hero.global_position+Vector3.UP*0.8)):
			var query := PhysicsRayQueryParameters3D.create(center+Vector3.UP*0.6,hero.global_position+Vector3.UP*0.8,1,[get_rid()])
			var hit := get_world_3d().direct_space_state.intersect_ray(query)
			if hit.is_empty() or hit.get("collider")==hero: hero.take_hit(melee_damage,center)
	return true

func _tick_charge(delta: float) -> void:
	var motion := charge_direction*minf(charge_left,minf(7.0*delta,0.45))
	var probe:=motion+Vector3.DOWN*0.04
	if not bool(admission.call(self,probe)):
		velocity = Vector3.ZERO
		charge_left = 0.0
		_play("idle")
		return
	var before := global_position
	velocity = motion/maxf(delta,0.001)
	velocity.y = -0.1 if is_on_floor() else -2.0
	move_and_slide()
	var moved := global_position-before
	var offset := hero.global_position-global_position
	if not charge_hit and absf(offset.y)<=1.0 and Vector2(offset.x,offset.z).length()<=body_radius+0.65 and _in_charge_corridor() and _can_see_hero():
		charge_hit = true
		hero.take_hit(melee_damage,global_position)
	charge_left = maxf(0.0,charge_left-motion.length())
	if is_on_wall() or Vector2(moved.x,moved.z).length()<motion.length()*0.25: charge_left = 0.0
	if charge_left<=0.0: _play("idle")

func _fire_effect(at: Vector3) -> void:
	# Owner can supply the actual existing fire/explosion service.
	if bomb_effect.is_valid():
		bomb_effect.call(at,2.0)
		return
	# Reuse the existing optional PyroLux preset; bounded lifetime, visual only.
	var path := "res://addons/pyrolux_fx/presets/3d/fire_torch.tscn"
	var packed := load(path) as PackedScene if ResourceLoader.exists(path) else null
	var effect: Node3D
	if packed != null:
		var instance := packed.instantiate()
		if instance is Node3D: effect = instance
		else: instance.free()
	if effect == null:
		# Preset is optional (not present in the inspected remote tree).
		# Reuse existing lightweight voxel particle burst as a fallback.
		PIXEL_FEEDBACK.emit_feedback(get_parent() as Node3D,at+Vector3.UP*0.2,0.0,Color("#ff762b"),false)
		return
	add_child(effect)
	effect.top_level = true
	effect.global_position = at+Vector3.UP*0.2
	var timer := get_tree().create_timer(0.7)
	timer.timeout.connect(func():
		if is_instance_valid(effect): effect.queue_free()
	)

func _in_warned_line() -> bool:
	var offset := hero.global_position-attack_origin
	offset.y = 0.0
	var along := offset.dot(attack_direction)
	var lateral := (offset-attack_direction*along).length()
	# A narrow center line denotes the attack direction, with player capsule
	# allowance. Do not turn a locked windup to chase a sidestep.
	return along >= -0.3 and along <= attack_length+0.35 and lateral <= 0.55

func _in_charge_corridor() -> bool:
	var offset := hero.global_position-attack_origin
	offset.y = 0.0
	var along := offset.dot(charge_direction)
	return along >= -0.35 and along <= 6.35 and (offset-charge_direction*along).length() <= 1.15
