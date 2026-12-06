extends SceneTree
const POLICY=preload("res://scripts/world/underground_excavation_policy.gd")
const STORE=preload("res://scripts/world/voxel_section_store.gd")
var failures:=0

func check(ok:bool,message:String)->void:
	if not ok:
		failures+=1
		push_error("PHASE5C POLICY: "+message)

func _initialize()->void:
	check(POLICY.depth_allowed(Vector3i(0,24,0),30,false,true),"existing six-block depth changed")
	check(not POLICY.depth_allowed(Vector3i(0,23,0),30,false,true),"deep excavation enabled by default")
	check(POLICY.depth_allowed(Vector3i(0,6,0),30,true,true),"dry 24-block depth refused")
	check(not POLICY.depth_allowed(Vector3i(0,5,0),30,true,true),"over-depth excavation admitted")
	check(not POLICY.depth_allowed(Vector3i(0,6,0),30,true,false),"unaccepted island deep edit admitted")
	check(not POLICY.depth_allowed(Vector3i(0,-1,0),15,true,true),"new underwater excavation admitted")
	check(not POLICY.depth_allowed(Vector3i(0,47,0),30,true,true),"height bound relaxed")
	check(not POLICY.depth_allowed(Vector3i(0,-129,0),-124,true,true),"global vertical bound bypassed")
	var cell:=Vector3i(-16,16,-16)
	var halo:=POLICY.halo(cell)
	check(halo.size()==4 and halo.has("-2:1:-1") and halo.has("-1:0:-1") and halo.has("-1:1:-2"),"signed corner halo wrong")
	var store:=STORE.new()
	for section:Vector3i in halo.values():
		store.set_generated_uniform(section,3)
	check(not POLICY.exposed(store,cell,0),"buried stone admitted")
	store.set_edit(cell+Vector3i.LEFT,0)
	check(POLICY.exposed(store,cell,0),"real tunnel face refused")
	check(not POLICY.exposed(store,cell,3),"solid replacement admitted")
	store.remove_generated(Vector3i(-2,1,-1))
	check(not POLICY.exposed(store,cell,0),"unloaded neighbor treated as air")
	store.set_generated_uniform(Vector3i(-2,1,-1),3)
	store.set_temporary(cell+Vector3i.UP,true)
	check(not POLICY.exposed(store,cell,0),"temporary crater raced permanent edit")
	store.set_temporary(cell+Vector3i.UP,false)
	store.set_edit(cell,0)
	check(POLICY.exposed(store,cell,3),"supported tunnel construction refused")
	print("PHASE5C EXCAVATION POLICY: ",failures," failures")
	quit(0 if failures==0 else 1)
