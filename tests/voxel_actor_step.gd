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

func _wait(stream,section: Vector3i) -> bool:
	for i in 300:
		if stream.is_published(section): return true
		await create_timer(0.05).timeout
	return false

func _run() -> void:
	var stream := STREAM.new()
	root.add_child(stream)
	stream.configure(64012)
	var found := false
	var x := 0
	var z := 0
	var h := 0
	for dz in range(2,13):
		for dx in range(2,12):
			var a: int = stream.streamer.world.terrain.column(dx,dz).height
			var b: int = stream.streamer.world.terrain.column(dx+1,dz).height
			if a==b and (a & 15)>0 and (a & 15)<14:
				x=dx
				z=dz
				h=a
				found=true
				break
		if found: break
	check(found,"No suitable terrain for physical step fixture")
	if not found:
		stream.queue_free()
		await process_frame
		quit(1)
		return
	var section := Vector3i(0,(h-1)>>4,0)
	stream.show_section(section)
	check(await _wait(stream,section),"Step fixture section did not publish")
	check(stream.request_edit(Vector3i(x+1,h,z),3),"Could not stage the one-block step")
	check(await _wait(stream,section),"One-block step did not publish")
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
	body.position = Vector3(x+0.5,h+0.02,z+0.5)
	var gate := GATE.new(stream)
	gate.register_actor(body,0.2,1.4)
	var ready := false
	for i in 300:
		if gate.try_motion(body,Vector3.ZERO):
			ready=true
			break
		await create_timer(0.05).timeout
	check(ready,"Starting collision footprint did not become ready")
	for i in 4:
		await physics_frame
		body.velocity = Vector3(0,-1,0)
		body.move_and_slide()
	check(body.is_on_floor(),"Actor did not settle on the physical floor")
	var uphill := gate.plan_route(body,Vector3i(x+1,h+1,z))
	check(not uphill.is_empty() and uphill.back()==Vector3i(x+1,h+1,z),"Shared navigation could not plan the ascent")
	check(gate.plan_flat_route(body,Vector3i(x+1,h+1,z)).is_empty(),"Flat-only navigation accepted an ascent")
	var climbed := false
	for i in 120:
		if gate.try_step(body,Vector3(0.10,0,0)):
			climbed=true
			break
		await create_timer(0.05).timeout
	check(climbed and body.position.y > h+0.9 and body.position.x > x+1.0,"Actor could not physically climb the one-block step")
	var downhill := gate.plan_route(body,Vector3i(x,h,z))
	check(not downhill.is_empty() and downhill.back()==Vector3i(x,h,z),"Shared navigation could not plan the return")
	check(not stream.hide_section(section),"Occupied step section was unloaded")
	var descended := false
	for i in 180:
		await physics_frame
		var allow := gate.try_motion(body,Vector3(-0.025,0,0))
		body.velocity.x = -1.5 if allow else 0.0
		body.velocity.y -= 18.0/60.0
		body.move_and_slide()
		if body.position.y < h+0.15 and body.position.x < x+0.95:
			descended = true
			break
	check(descended and body.position.y >= h-0.1,"Actor could not safely return down the step")
	gate.unregister_actor(body)
	stream.set_actor_sections([])
	body.queue_free()
	await process_frame
	check(stream.request_edit(Vector3i(x+1,h+1,z),3),"Could not stage the tall wall")
	check(await _wait(stream,section),"Tall wall did not publish")
	var blocked_body := CharacterBody3D.new()
	blocked_body.collision_layer = 2
	blocked_body.collision_mask = 1
	var blocked_shape := CollisionShape3D.new()
	blocked_shape.shape = capsule
	blocked_shape.position.y = 0.7
	blocked_body.add_child(blocked_shape)
	root.add_child(blocked_body)
	blocked_body.position = Vector3(x+0.5,h+0.02,z+0.5)
	gate.register_actor(blocked_body,0.2,1.4)
	for i in 4:
		await physics_frame
		blocked_body.velocity = Vector3(0,-1,0)
		blocked_body.move_and_slide()
	var wall_origin := blocked_body.position
	check(not gate.try_step(blocked_body,Vector3(0.10,0,0)) and blocked_body.position == wall_origin,"Two-block wall was bypassed")
	gate.unregister_actor(blocked_body)
	stream.set_actor_sections([])
	blocked_body.queue_free()
	stream.queue_free()
	await process_frame
	print("VOXEL ACTOR STEP RESULT: %d failures" % failures)
	quit(0 if failures==0 else 1)
