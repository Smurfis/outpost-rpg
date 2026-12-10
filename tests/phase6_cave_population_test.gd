extends SceneTree
const GUARD=preload("res://scripts/world/natural_cave_goblin.gd")
const OBJECT=preload("res://scripts/interaction/world_object.gd")
const POP=preload("res://scripts/world/natural_cave_population.gd")
var failures:=0

class FixtureIsland extends Node3D:
	var owned_areas:Array[Rect2i]=[Rect2i(144,0,48,48)]
	var _loaded:Dictionary={}
	var column_population_gate:Callable
	func _recovery_blocks_chunk(_key:Vector2i)->bool:
		return true

func check(ok:bool,message:String)->void:
	if not ok:
		failures+=1
		push_error("PHASE6 POPULATION: "+message)

func _initialize()->void:
	call_deferred("_run")

func _run()->void:
	var island:=FixtureIsland.new()
	root.add_child(island)
	var guard:=GUARD.new()
	island.add_child(guard)
	guard.set_physics_process(false)
	guard.island_root=island
	guard.position=Vector3(150.5,4,5.5)
	check(not guard.admit_guardian_motion(Vector3.ZERO),"owned guard admitted without physical world")
	check(not guard.population_target_ready(),"unadmitted guard targetable")
	guard.position=Vector3(130.5,4,5.5)
	check(guard.admit_guardian_motion(Vector3.ZERO),"legacy motion rejected")
	check(not guard.admit_guardian_motion(Vector3(20,0,0)),"unadmitted owner crossing accepted")
	var pop:=POP.new()
	pop.ore_key=Vector2i(144,0)
	pop.guard_key=Vector2i(144,0)
	pop.ore_at=Vector3(150.5,4,5.5)
	island._loaded[pop.ore_key]=[]
	island.column_population_gate=func(_key:Vector2i)->bool: return false
	check(not pop.support_ready(island,pop.ore_key,pop.ore_at),"closed column support accepted")
	var ore:=OBJECT.new()
	island.add_child(ore)
	ore.support_guard=func()->bool: return false
	check(not ore.population_target_ready(),"unsupported ore targetable")
	# Direct interaction must return before dereferencing game or granting loot.
	ore.interact(null)
	ore.support_guard=func()->bool: return true
	check(ore.population_target_ready(),"supported target rejected")
	pop.ore_actor=ore
	pop.guard_actor=guard
	pop.pending=true
	pop.ore_pending=true
	pop.unload(pop.guard_key)
	check(not pop.pending and not pop.ore_pending and not ore.visible and not guard.native_reserved,"unload retained active population state")
	print("PHASE6 POPULATION: ",failures," failures")
	quit(0 if failures==0 else 1)
