extends SceneTree
const ACCESS=preload("res://scripts/world/mine_access.gd")
func _initialize()->void:
	call_deferred("_run")
func _run()->void:
	var access:=ACCESS.new()
	access.height=3
	access.seal_chunks={Vector2i.ZERO:[Vector2i.ZERO,Vector2i(1,0)]}
	access.roofed={Vector2i.ZERO:2,Vector2i(1,0):2}
	for y in range(2,5):
		for x in range(2):
			access.work_order.append(Vector3i(x,y,0))
	var island:=Node3D.new()
	root.add_child(island)
	var members:Array=[]
	access.restore_steps(1)
	access.populate(Vector2i.ZERO,island,members)
	assert(members.size()==1 and members[0].get_child_count()==2)
	assert(members[0].get_child(0) is CollisionShape3D)
	assert(members[0].get_child(0).position==Vector3(0.5,2.5,0.5))
	var second:Array=[]
	access.restore_steps(3)
	access.populate(Vector2i.ZERO,island,second)
	assert(second[0].get_child_count()==4)
	var full:Array=[]
	access.closed=true
	access.populate(Vector2i.ZERO,island,full)
	assert(full[0].get_child_count()==7)
	var empty:Array=[]
	access.closed=false
	access.restore_steps(0)
	access.populate(Vector2i.ZERO,island,empty)
	assert(empty.is_empty())
	island.queue_free()
	await process_frame
	print("MINE BUILDER BARRICADE TEST PASS")
	quit(0)
