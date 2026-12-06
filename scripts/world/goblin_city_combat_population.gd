extends Node3D
## Main-thread population owner adapter. Input is the owning settlement's
## semantic markers in city-local coordinates. Caller supplies actual physical
## admission, navigation, segment readiness, and durable death ownership.
## No autonomous section requests, save writes, or modifications to the player.
const ACTOR = preload("res://scripts/world/goblin_city_combat_actor.gd")
const VISUAL = preload("res://scripts/world/goblin_city_visual.gd")
const PROJECTILE = preload("res://scripts/world/goblin_city_projectile.gd")
const MAX_ACTIVE := 12
const MAX_SHOTS := 24
const SPAWN_DISTANCE := 24.0
const RETIRE_DISTANCE := 32.0
var hero: CharacterBody3D
var settlement_origin := Vector3.ZERO
var rows: Array[Dictionary] = []
var actors: Dictionary = {}
var projectiles: Node3D
var admit: Callable
var register_body: Callable
var unregister_body: Callable
var route_fn: Callable
var route_edge_ready:Callable
var segment_ready: Callable
var spawn_ready: Callable
var retire_state: Callable
var is_defeated: Callable
var death_fn: Callable
var terrain_impact: Callable
var bomb_effect: Callable
var large_spawn_ready: Callable
var active := false
var clock := 0.0

## All callbacks must belong to the same world integration owner.
## register(body,radius,height) -> bool; unregister(body)
## admit(body,motion) -> bool; route(body,world_goal) -> Array[Vector3i]
## spawn_ready(world_feet) -> bool; segment_ready(from,to) -> bool
## restore_state(id) -> Dictionary; retire_state(id,Dictionary)
## is_defeated(id) -> bool; death_fn(id) (owner handles durable rewards)
var restore_state: Callable

func configure(faction: String, markers: Array, origin: Vector3, target: CharacterBody3D, hooks: Dictionary) -> bool:
	if active or faction != "goblin" or not is_instance_valid(target) or not origin.is_finite(): return false
	for key in ["register","unregister","admit","route","spawn_ready","segment_ready","restore_state","retire_state","is_defeated","death"]:
		if not hooks.get(key) is Callable or not hooks[key].is_valid(): return false
	var accepted: Array[Dictionary] = []
	var ids := {}
	for marker in markers:
		if not marker is Dictionary: continue
		var id := str(marker.get("id",""))
		var choice := VISUAL.model_for_role(str(marker.get("role","")))
		if id.is_empty() or ids.has(id) or not marker.get("position") is Vector3i or not ACTOR.DEFINITIONS.has(choice): continue
		ids[id] = true
		accepted.append(marker.duplicate(true))
	accepted.sort_custom(func(a: Dictionary,b: Dictionary) -> bool: return str(a.id)<str(b.id))
	rows = accepted
	settlement_origin = origin
	hero = target
	register_body = hooks.register
	unregister_body = hooks.unregister
	admit = hooks.admit
	route_fn = hooks.route
	if hooks.get("route_edge_ready") is Callable: route_edge_ready=hooks.route_edge_ready
	spawn_ready = hooks.spawn_ready
	segment_ready = hooks.segment_ready
	restore_state = hooks.restore_state
	retire_state = hooks.retire_state
	is_defeated = hooks.is_defeated
	death_fn = hooks.death
	if hooks.get("terrain_impact") is Callable: terrain_impact = hooks.terrain_impact
	if hooks.get("bomb_effect") is Callable: bomb_effect = hooks.bomb_effect
	if hooks.get("large_spawn_ready") is Callable: large_spawn_ready = hooks.large_spawn_ready
	projectiles = Node3D.new()
	projectiles.name = "GoblinProjectiles"
	add_child(projectiles)
	projectiles.top_level = true
	projectiles.global_transform = Transform3D.IDENTITY
	active = true
	return true

func _physics_process(delta: float) -> void:
	if not active or not is_instance_valid(hero): return
	clock += delta
	if clock < 0.2: return
	clock = 0.0
	for id in actors.keys():
		var actor = actors[id]
		if not is_instance_valid(actor):
			actors.erase(id)
			continue
		if not actor.alive:
			if actor.death_left <= 0.0: _retire(id)
			continue
		if hero.global_position.distance_to(actor.home)>RETIRE_DISTANCE:
			_retire(id)
			continue
		if not actor.admitted: actor.activate()
	if actors.size() >= MAX_ACTIVE: return
	# One new candidate per tick; defer until published and supported.
	for marker in rows:
		var id: String = marker.id
		if actors.has(id) or bool(is_defeated.call(id)): continue
		var feet := settlement_origin+Vector3(marker.position)+Vector3(0.5,0,0.5)
		if hero.global_position.distance_to(feet)>SPAWN_DISTANCE: continue
		if not bool(spawn_ready.call(feet)): continue
		var choice := VISUAL.model_for_role(str(marker.role))
		if choice == "siege-cyclops" and not terrain_impact.is_valid(): continue
		if choice in ["wolf-rider","siege-cyclops"]:
			var radius := 0.9 if choice == "siege-cyclops" else 0.65
			var height := 3.6 if choice == "siege-cyclops" else 2.0
			if not large_spawn_ready.is_valid() or not bool(large_spawn_ready.call(feet,radius,height)): continue
		_spawn(marker,feet)
		break

func _spawn(marker: Dictionary, feet: Vector3) -> void:
	var id: String = marker.id
	var actor = ACTOR.new()
	if not actor.configure(marker,hero,admit,route_fn,_shoot,death_fn,terrain_impact,segment_ready):
		actor.free()
		return
	actor.bomb_effect = bomb_effect
	actor.route_edge_ready=route_edge_ready
	var state: Variant = restore_state.call(id)
	if state is Dictionary:
		var raw: Variant = state.get("hp",actor.max_hp)
		if (raw is float or raw is int) and is_finite(float(raw)) and float(raw)>0.0:
			actor.hp = clampf(float(raw),1.0,actor.max_hp)
	actor.position = to_local(feet)
	add_child(actor)
	if not bool(register_body.call(actor,actor.body_radius,actor.body_height)):
		remove_child(actor)
		actor.queue_free()
		return
	actors[id] = actor
	actor.activate()

func _shoot(shooter: CharacterBody3D,target: CharacterBody3D,kind: String,damage: float,aim: Vector3 = Vector3.INF,id: String = "") -> void:
	if not active or projectiles.get_child_count()>=MAX_SHOTS: return
	var shot = PROJECTILE.new()
	if shot.configure(shooter,target,kind,damage,segment_ready,aim,id,terrain_impact): projectiles.add_child(shot)
	else: shot.free()

func _retire(id: String) -> void:
	var actor = actors[id]
	actors.erase(id)
	if not is_instance_valid(actor): return
	# A queued node can otherwise still be processed/targeted this frame.
	actor._cancel_attack()
	actor.admitted = false
	actor.set_physics_process(false)
	actor.collision_layer = 0
	actor.collision_mask = 0
	actor.remove_from_group("enemies")
	actor.remove_from_group("goblin_allies")
	actor.remove_from_group("map_creatures")
	if is_instance_valid(actor.aura): actor.aura.set_physics_process(false)
	retire_state.call(id,{"hp":actor.hp,"alive":actor.alive})
	unregister_body.call(actor)
	actor.queue_free()

## Explicit lifecycle call before the owner's stream or persistence shuts down.
func shutdown() -> void:
	active = false
	for id in actors.keys(): _retire(id)
	if is_instance_valid(projectiles):
		for shot in projectiles.get_children():
			shot.set_physics_process(false)
		projectiles.queue_free()
	rows.clear()
