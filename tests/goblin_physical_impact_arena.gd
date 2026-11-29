extends SceneTree
const ARENA = preload("res://scripts/world/goblin_impact_arena.gd")
var blocked := false
var failures := 0

func _initialize() -> void:
	call_deferred("_run")

func check(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
		push_error(label)

func _ticks(count: int) -> void:
	for i in count: await physics_frame

func _ray(x: float,z: float) -> float:
	var query := PhysicsRayQueryParameters3D.create(Vector3(x,3,z),Vector3(x,-3,z),1)
	var hit := root.world_3d.direct_space_state.intersect_ray(query)
	return -99.0 if hit.is_empty() else float(hit.position.y)

func _run() -> void:
	var arena := ARENA.new()
	root.add_child(arena)
	check(arena.setup(func(_p): return blocked),"Physical arena setup")
	arena.set_physics_process(false)
	await _ticks(3)
	check(absf(_ray(15.5,8.5))<0.01 and absf(_ray(17.5,8.5))<0.01,"Original seam floor collision")
	check(arena.impact("slam",Vector3(16,0,8.5),2.0,1,20.0),"Section seam crater")
	await _ticks(3)
	check(absf(_ray(15.5,8.5)+1.0)<0.01 and absf(_ray(17.5,8.5)+1.0)<0.01,"Actual collision one block lower on both sides")
	check(absf(_ray(16.5,8.5))<0.01,"Protected center remains")
	check(arena.foot_height(15,8)==-1 and arena.foot_height(17,8)==-1,"Navigation reads changed occupancy")
	check(arena.base.voxel_at(Vector3i(15,-1,8))==1 and arena.base.edits.is_empty(),"Permanent base unchanged")
	arena.service.tick(10.0)
	check(arena.impact("boulder",Vector3(16,0,8.5),3.0,1,20.0),"Overlapping boulder")
	await _ticks(3)
	check(absf(_ray(15.5,8.5)+1.0)<0.01,"Overlapping blast not deeper")
	blocked = true
	arena.service.tick(21.0)
	await _ticks(3)
	check(absf(_ray(15.5,8.5)+1.0)<0.01,"Occupied restoration deferred")
	blocked = false
	for i in 4: arena.service.tick(0.1)
	await _ticks(3)
	check(absf(_ray(15.5,8.5))<0.01 and absf(_ray(17.5,8.5))<0.01,"Original physical collision restored")
	check(arena.foot_height(15,8)==0 and arena.effective.edits.is_empty(),"Effective occupancy restored")
	arena.free()
	print("GOBLIN PHYSICAL IMPACT RESULT: %d failures" % failures)
	quit(0 if failures==0 else 1)
