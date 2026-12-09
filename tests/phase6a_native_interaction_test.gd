extends SceneTree
## Real physics ray checks, independent of camera/shader clipping.
const PATH=preload("res://scripts/navigation/crafting_station_path.gd")

class FixtureGame extends Node3D:
	var hero:CharacterBody3D

var failures:=0

func check(ok:bool,message:String)->void:
	if not ok:
		failures+=1
		push_error("PHASE6A REACH: "+message)

func body_at(parent:Node3D,at:Vector3,extent:Vector3)->StaticBody3D:
	var body:=StaticBody3D.new()
	body.collision_layer=1
	body.collision_mask=0
	var collider:=CollisionShape3D.new()
	var shape:=BoxShape3D.new()
	shape.size=extent
	collider.shape=shape
	body.add_child(collider)
	parent.add_child(body)
	body.position=at
	return body

func _initialize()->void:
	call_deferred("_run")

func _run()->void:
	var game:=FixtureGame.new()
	root.add_child(game)
	game.hero=CharacterBody3D.new()
	game.add_child(game.hero)
	var target:=Node3D.new()
	game.add_child(target)
	target.position=Vector3(3,0,0)
	var target_body:=body_at(target,Vector3(0,0.6,0),Vector3(0.6,1.2,0.6))
	await physics_frame
	await physics_frame
	check(PATH.interaction_visible(game,Vector3.ZERO,target.global_position,target),"own target collider blocked interaction")
	check(not PATH.interaction_visible(game,Vector3.ZERO,target.global_position),"unrelated collider accepted as empty ray")
	var rock:=body_at(game,Vector3(1.5,0.7,0),Vector3(0.8,2,2))
	rock.set_meta("physical_voxel_section",true)
	await physics_frame
	await physics_frame
	check(not PATH.interaction_visible(game,Vector3.ZERO,target.global_position,target),"physical wall allowed interaction")
	rock.set_meta("world_target",target)
	check(not PATH.interaction_visible(game,Vector3.ZERO,target.global_position,target),"terrain falsely treated as target")
	rock.queue_free()
	await process_frame
	await physics_frame
	await physics_frame
	check(PATH.interaction_visible(game,Vector3.ZERO,target.global_position,target),"removed obstruction left stale reach")
	target_body.queue_free()
	await process_frame
	await physics_frame
	await physics_frame
	check(PATH.interaction_visible(game,Vector3.ZERO,target.global_position,target),"open air path rejected")
	print("PHASE6A REACH: ",failures," failures")
	quit(0 if failures==0 else 1)
