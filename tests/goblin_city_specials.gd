extends SceneTree
const ACTOR = preload("res://scripts/world/goblin_city_combat_actor.gd")
const SHOT = preload("res://scripts/world/goblin_city_projectile.gd")
class Hero extends CharacterBody3D:
	var hits := 0
	func take_hit(_amount: float,_source: Vector3 = Vector3.ZERO) -> void:
		hits += 1
var hero: Hero
var allowed := true
var failures := 0
var requests: Array[Dictionary] = []
var shots: Array[Dictionary] = []

func _initialize() -> void:
	call_deferred("_run")

func check(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
		push_error(label)

func _admit(_body: CharacterBody3D,_motion: Vector3) -> bool:
	return allowed

func _ready_segment(_a: Vector3,_b: Vector3) -> bool:
	return allowed

func _route(_body: CharacterBody3D,_goal: Vector3) -> Array[Vector3i]:
	return []

func _impact(id: String,at: Vector3,radius: float,depth: int,recovery: float) -> bool:
	requests.append({"id":id,"at":at,"radius":radius,"depth":depth,"recovery":recovery})
	return true

func _shot(_source: CharacterBody3D,_hero: CharacterBody3D,kind: String,damage: float,aim: Vector3=Vector3.INF,id: String="") -> void:
	shots.append({"kind":kind,"damage":damage,"aim":aim,"id":id})

func _actor(role: String) -> Node3D:
	var actor = ACTOR.new()
	if not actor.configure({"id":role,"role":role},hero,_admit,_route,_shot,Callable(),_impact,_ready_segment):
		actor.free()
		check(false,"Configure "+role)
		return null
	root.add_child(actor)
	actor.set_physics_process(false)
	check(actor.activate(),"Activate "+role)
	return actor

func _ticks(count: int) -> void:
	for i in count: await physics_frame

func _run() -> void:
	var floor_body := StaticBody3D.new()
	floor_body.collision_layer = 1
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(40,1,40)
	shape.shape = box
	floor_body.position.y = -0.5
	floor_body.add_child(shape)
	root.add_child(floor_body)
	hero = Hero.new()
	hero.collision_layer = 1
	hero.collision_mask = 1
	var hitbox := CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.35
	capsule.height = 1.65
	hitbox.shape = capsule
	hitbox.position.y = 0.825
	hero.add_child(hitbox)
	hero.position = Vector3(4,0,0)
	root.add_child(hero)
	await _ticks(3)
	var bomber = _actor("workshop")
	if bomber != null:
		check(bomber._begin_attack(Vector3(4,0,0),4.0,true) and bomber.warning!=null,"Bomber creates red AoE")
		check(hero.hits==0,"Windup has no immediate damage")
		hero.position = Vector3(4,0,4)
		await _ticks(2)
		bomber._resolve_attack(false)
		check(hero.hits==0 and bomber.warning==null,"Sidestep dodges locked blast")
		hero.position = Vector3(4,0,0)
		await _ticks(2)
		check(bomber._begin_attack(Vector3(4,0,0),4.0,true),"Second bomb")
		bomber._resolve_attack(true)
		check(hero.hits==1,"Blast hits once in marked circle")
		bomber.receive_damage(1000.0)
		check(bomber.warning==null,"Death clears warning")
		bomber.free()
	var wolf = _actor("outdoor_patrol")
	if wolf != null:
		check(wolf.body_radius>0.35,"Wolf has larger capsule")
		check(wolf._begin_attack(Vector3(4,0,0),4.0,false) and wolf.pending_attack=="charge" and wolf.warning!=null,"Wolf telegraphs charge")
		wolf._resolve_attack(false)
		check(wolf.charge_left==6.0,"Bounded charge starts")
		allowed = false
		var before: Vector3 = wolf.global_position
		wolf._tick_charge(0.016)
		check(wolf.charge_left==0.0 and wolf.global_position==before,"Charge refuses unavailable terrain")
		allowed = true
		wolf.free()
	hero.position = Vector3(2,0,0)
	await _ticks(2)
	var cyclops = _actor("siege_encounter")
	if cyclops != null:
		check(cyclops.body_height>2.0 and cyclops.is_in_group("goblin_allies"),"Cyclops large allied actor")
		check(cyclops._begin_attack(Vector3(2,0,0),2.0,true) and cyclops.pending_attack=="slam","Cyclops attack 1 slam")
		cyclops._resolve_attack(true)
		check(requests.size()==1 and requests[0].depth==1 and requests[0].radius==2.0,"Slam requests one-layer crater")
		check(cyclops._begin_attack(Vector3(2,0,0),2.0,true) and cyclops.pending_attack=="kick","Cyclops alternates attack 2")
		cyclops._resolve_attack(true)
		check(requests.size()==1,"Ordinary kick does not excavate")
		hero.position = Vector3(7,0,0)
		await _ticks(2)
		check(cyclops._begin_attack(Vector3(7,0,0),7.0,false) and cyclops.pending_attack=="boulder","Cyclops telegraphs boulder")
		cyclops._resolve_attack(false)
		check(shots.size()==1 and shots[0].kind=="boulder" and requests.size()==1,"Throw does not excavate before impact")
		if shots.size()==1:
			var rock := SHOT.new()
			check(rock.configure(cyclops,hero,"boulder",20.0,_ready_segment,shots[0].aim,shots[0].id,_impact),"Boulder configured")
			root.add_child(rock)
			await _ticks(120)
			check(requests.size()==2 and requests[1].radius==3.0 and requests[1].depth==1,"Physical boulder contact requests crater once")
		cyclops.free()
	hero.free()
	floor_body.free()
	print("GOBLIN SPECIALS RESULT: %d failures" % failures)
	quit(0 if failures==0 else 1)
