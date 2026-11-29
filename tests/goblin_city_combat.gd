extends SceneTree
## Physical fixture with real Godot bodies, imported models and raycast
## projectiles. Flat terrain only; mainland retention remains owner-tested.
const POP = preload("res://scripts/world/goblin_city_combat_population.gd")
const SHOT = preload("res://scripts/world/goblin_city_projectile.gd")
class Hero extends CharacterBody3D:
	var hits := 0
	var damage := 0.0
	func take_hit(amount: float, _source: Vector3 = Vector3.ZERO) -> void:
		hits += 1
		damage += amount
var failures := 0
var allowed := false
var registered := {}
var defeated_ids := {}
var saved := {}
var deaths := 0

func _initialize() -> void:
	call_deferred("_run")

func check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		push_error(message)

func _ticks(count: int) -> void:
	for i in count: await physics_frame

func _static_box(at: Vector3, size: Vector3) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.collision_layer = 1
	body.collision_mask = 0
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	body.add_child(shape)
	body.position = at
	root.add_child(body)
	return body

func _register(body: CharacterBody3D, _radius: float, _height: float) -> bool:
	registered[body.get_instance_id()] = true
	return true

func _unregister(body: CharacterBody3D) -> void:
	registered.erase(body.get_instance_id())

func _admit(body: CharacterBody3D, motion: Vector3) -> bool:
	return allowed and registered.has(body.get_instance_id()) and motion.length() <= 0.5

func _route(_body: CharacterBody3D, _goal: Vector3) -> Array[Vector3i]:
	return []

func _restore(id: String) -> Dictionary:
	return saved.get(id,{})

func _retire(id: String, state: Dictionary) -> void:
	saved[id] = state

func _dead(id: String) -> bool:
	return defeated_ids.has(id)

func _death(id: String) -> void:
	if not defeated_ids.has(id):
		defeated_ids[id] = true
		deaths += 1

func _run() -> void:
	var floor_body := _static_box(Vector3(0,-0.5,0),Vector3(80,1,80))
	var hero := Hero.new()
	hero.collision_layer = 1
	hero.collision_mask = 1
	var shape := CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.35
	capsule.height = 1.65
	shape.shape = capsule
	shape.position.y = 0.825
	hero.add_child(shape)
	hero.position = Vector3(0.5,0,0.5)
	root.add_child(hero)
	var population = POP.new()
	root.add_child(population)
	var hooks := {
		"register":_register,"unregister":_unregister,"admit":_admit,
		"route":_route,"spawn_ready":func(_feet): return allowed,
		"segment_ready":func(_a,_b): return allowed,
		"restore_state":_restore,"retire_state":_retire,
		"is_defeated":_dead,"death":_death,
	}
	var markers := [
		{"id":"grunt","role":"resident","position":Vector3i(1,0,0)},
		{"id":"grunt","role":"resident","position":Vector3i(1,0,0)},
		{"id":"drummer","role":"plaza","position":Vector3i(4,0,0)},
		{"id":"archer","role":"guard_post","position":Vector3i(7,0,0)},
		{"id":"king","role":"palace","position":Vector3i(3,0,3)},
	]
	check(not population.configure("human",markers,Vector3.ZERO,hero,hooks),"Non-goblin settlement rejected")
	check(population.configure("goblin",markers,Vector3.ZERO,hero,hooks),"Goblin hooks configured")
	await _ticks(30)
	check(population.actors.is_empty(),"Unpublished floors do not spawn actors")
	allowed = true
	await _ticks(90)
	check(population.actors.size()==3,"Deduplicated bounded supported population")
	if population.actors.size()!=3:
		population.shutdown()
		quit(1)
		return
	var grunt = population.actors["grunt"]
	var drummer = population.actors["drummer"]
	var archer = population.actors["archer"]
	check(grunt.admitted and drummer.admitted and archer.admitted,"Bodies admitted")
	check(hero.hits>0,"Live attack windup damages hero")
	grunt.receive_damage(10.0)
	var hurt_hp: float = grunt.hp
	# No other attacks target the grunt; actual Area3D pulse must heal.
	await _ticks(210)
	check(grunt.hp>hurt_hp,"Drummer heals actual overlapping allied body")
	# Stop automatic attacks to isolate the swept projectile assertions.
	population.set_physics_process(false)
	for actor in population.actors.values():
		actor.set_physics_process(false)
		if is_instance_valid(actor.aura): actor.aura.set_physics_process(false)
	for shot in population.projectiles.get_children(): shot.queue_free()
	await _ticks(3)
	var before := hero.hits
	var wall := _static_box(Vector3(3.5,1.0,0.5),Vector3(0.4,2,2))
	await _ticks(3)
	population._shoot(archer,hero,"arrow",7.0)
	await _ticks(70)
	check(hero.hits==before,"Wall blocks arrow damage")
	wall.queue_free()
	await _ticks(4)
	population._shoot(archer,hero,"magic",8.0)
	await _ticks(80)
	check(hero.hits==before+1,"Magic projectile damages once on actual collision")
	grunt.receive_damage(1000.0)
	grunt.receive_damage(1000.0)
	check(not grunt.alive and deaths==1,"Death notification exactly once")
	population.shutdown()
	await _ticks(3)
	check(registered.is_empty(),"Owner registrations released on shutdown")
	check(saved.has("grunt") and saved.grunt.alive==false,"Defeat and retirement state passed to owner")
	population.queue_free()
	hero.queue_free()
	floor_body.queue_free()
	await process_frame
	print("GOBLIN CITY COMBAT RESULT: %d failures" % failures)
	quit(0 if failures==0 else 1)
