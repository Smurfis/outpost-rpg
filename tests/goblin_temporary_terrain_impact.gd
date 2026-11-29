extends SceneTree
const IMPACT = preload("res://scripts/world/goblin_temporary_terrain_impact.gd")
var failures := 0
var removed := {}
var revisions := {}
var blocked := false
var commits := 0

func _initialize() -> void:
	call_deferred("_run")

func check(ok: bool, description: String) -> void:
	if not ok:
		failures += 1
		push_error(description)

func _read(x: int,z: int) -> Dictionary:
	var p := Vector3i(x,-1,z)
	return {"position":p,"material":3,"revision":int(revisions.get(p,1)),"eligible":p!=Vector3i(0,-1,0)}

func _publish(rows: Array) -> bool:
	if blocked: return false
	for row in rows:
		if row.remove and int(revisions.get(row.position,1))!=row.revision: return false
	# Restores clear overlay only; never overwrite the newer base revision.
	for row in rows:
		if row.remove: removed[row.position] = row.material
		else: removed.erase(row.position)
	commits += 1
	return true

func _run() -> void:
	var service := IMPACT.new()
	check(service.configure(_read,_publish),"Configure")
	check(not service.impact("deep",Vector3.ZERO,2.0,2,20.0),"Reject deeper impact")
	blocked = true
	check(not service.impact("first",Vector3.ZERO,2.0,1,20.0) and removed.is_empty() and service.cells.is_empty(),"Rejected publication changes nothing")
	blocked = false
	check(service.impact("first",Vector3.ZERO,2.0,1,20.0),"Slam accepted")
	var count := removed.size()
	check(count>0 and not removed.has(Vector3i(0,-1,0)),"Protected floor excluded")
	check(not service.impact("first",Vector3.ZERO,2.0,1,20.0),"Duplicate impact rejected")
	service.tick(10.0)
	var prior_commits := commits
	check(service.impact("second",Vector3.ZERO,2.0,1,20.0),"Overlap refreshes")
	check(removed.size()==count and commits==prior_commits,"Overlap does not dig another layer or republish")
	service.tick(11.0)
	check(removed.size()==count,"Original expiry extended")
	blocked = true
	service.tick(10.0)
	check(removed.size()==count,"Blocked restoration deferred")
	blocked = false
	var changed: Vector3i = removed.keys()[0]
	revisions[changed] = 2
	for i in range(4): service.tick(0.1)
	check(removed.is_empty() and service.cells.is_empty(),"Overlay fully restored")
	check(revisions[changed]==2,"New permanent revision preserved")
	print("GOBLIN TEMPORARY IMPACT RESULT: %d failures" % failures)
	quit(0 if failures==0 else 1)
