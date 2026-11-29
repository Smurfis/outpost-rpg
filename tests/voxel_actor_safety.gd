extends SceneTree
const STREAM = preload("res://scripts/world/voxel_physical_stream.gd")
const GATE = preload("res://scripts/world/voxel_actor_safety.gd")
var failures := 0

func check(ok: bool,message: String) -> void:
	if not ok:
		failures += 1
		push_error(message)

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var stream := STREAM.new()
	root.add_child(stream)
	stream.configure(64012)
	var height: int = stream.streamer.world.terrain.column(4,4).height
	var body := CharacterBody3D.new()
	body.collision_layer = 2
	body.collision_mask = 1
	var collider := CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.2
	capsule.height = 1.4
	collider.shape = capsule
	collider.position.y = 0.7
	body.add_child(collider)
	root.add_child(body)
	body.global_position = Vector3(4.5,height+0.02,4.5)
	var gate := GATE.new(stream)
	check(gate.register_actor(body,0.2,1.4),"Physical actor registration failed")
	var request := [{"body":body,"motion":Vector3.ZERO,"radius":0.2,"height":1.4}]
	check(not gate.reserve_motion(request),"Actor was accepted before sections loaded")
	var ready := false
	for i in 300:
		await create_timer(0.05).timeout
		if gate.reserve_motion(request):
			ready = true
			break
	check(ready,"Actor's initial collision footprint never became ready")
	if ready:
		var section := Vector3i(0,(height-1)>>4,0)
		check(gate.try_motion(body,Vector3.ZERO),"Registered player could not reserve its ready footprint")
		check(not gate.plan_flat_route(body,Vector3i(4,height,4)).is_empty(),"Shared navigation rejected the actor's current floor")
		var npc := CharacterBody3D.new()
		npc.collision_layer = 2
		npc.collision_mask = 1
		var npc_shape := CollisionShape3D.new()
		npc_shape.shape = capsule
		npc_shape.position.y = 0.7
		npc.add_child(npc_shape)
		root.add_child(npc)
		npc.global_position = Vector3(4.5,height+0.02,4.5)
		check(gate.register_actor(npc,0.2,1.4),"NPC registration failed")
		check(gate.try_motion(npc,Vector3.ZERO),"NPC could not reserve shared collision")
		check(not gate.plan_flat_route(npc,Vector3i(4,height,4)).is_empty(),"NPC could not use shared navigation")
		await physics_frame
		var npc_before := npc.global_position
		if gate.try_motion(npc,Vector3(0.05,0,0)):
			npc.velocity = Vector3(1,-1,0)
			npc.move_and_slide()
			check(npc.global_position.x > npc_before.x and npc.global_position.y >= height-0.05,"NPC physical movement failed")
		else:
			check(false,"NPC movement on supported ground was rejected")
		check(not stream.hide_section(section),"Section beneath an actor was unloaded")
		await physics_frame
		await physics_frame
		var start := body.global_position
		request[0].motion = Vector3(0.05,0,0)
		if gate.reserve_motion(request):
			body.velocity = Vector3(1,-1,0)
			body.move_and_slide()
			check(body.global_position.x > start.x and body.global_position.y >= height-0.05,"CharacterBody movement failed or fell through the floor")
		else:
			check(false,"A short move across supported floor was rejected")
		request[0].motion = Vector3(0.6,0,0)
		check(not gate.reserve_motion(request),"Oversized movement bypassed coverage checks")
		check(not stream.hide_section(section),"Rejected movement cleared previous retention")
		var other := CharacterBody3D.new()
		root.add_child(other)
		other.global_position = Vector3(1604,height+0.02,1604)
		check(gate.register_actor(other,0.2,1.4),"Second actor registration failed")
		request[0].motion = Vector3.ZERO
		request.append({"body":other,"motion":Vector3.ZERO,"radius":0.2,"height":1.4})
		check(not gate.reserve_motion(request),"Second actor entered unloaded terrain")
		check(not gate.try_motion(body,Vector3.ZERO),"Registered actors did not share coverage checks")
		check(not stream.hide_section(section),"Pending second actor cleared the first actor's retention")
		gate.unregister_actor(other)
		other.queue_free()
		gate.unregister_actor(npc)
		npc.queue_free()
	stream.set_actor_sections([])
	body.queue_free()
	stream.queue_free()
	await process_frame
	print("VOXEL ACTOR SAFETY RESULT: %d failures" % failures)
	quit(0 if failures==0 else 1)
