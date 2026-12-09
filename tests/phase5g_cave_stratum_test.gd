extends SceneTree
const APERTURE=preload("res://scripts/world/underground_aperture.gd")
const STORE=preload("res://scripts/world/voxel_section_store.gd")
const ROOM=preload("res://scripts/world/connected_room_cells.gd")
var failures:=0

func check(ok:bool,message:String)->void:
	if not ok:
		failures+=1
		push_error("PHASE5G STRATUM: "+message)

func _initialize()->void:
	var low:=Vector3i(-16,14,-1)
	var high:=low+Vector3i.UP*4
	var neighbor:=low+Vector3i.RIGHT
	var cells:Array[Vector3i]=[high,neighbor,low]
	check(APERTURE.stratum_cells(cells,low).has(low) and not APERTURE.stratum_cells(cells,low).has(high),"upper turn replaced occupied lower air band")
	cells.reverse()
	check(APERTURE.stratum_cells(cells,high).has(high) and not APERTURE.stratum_cells(cells,high).has(low),"lower turn replaced occupied upper air band")
	var store:=STORE.new()
	for sy:int in [0,1]: store.set_generated_uniform(Vector3i(-1,sy,-1),3)
	var a:=low
	var b:=neighbor+Vector3i.UP
	for p:Vector3i in [a,a+Vector3i.UP,a+Vector3i.UP*2,b,b+Vector3i.UP]:
		store.set_edit(p,0)
	var allow:=func(_p:Vector3i)->bool:return true
	check(ROOM.collect(store,a,4,4,16,allow).has(b),"admitted stepped room disconnected")
	var reject:=func(p:Vector3i)->bool:return p!=a+Vector3i.UP*2
	check(not ROOM.collect(store,a,4,4,16,reject).has(b),"unready vertical headroom admitted")
	store.set_edit(a+Vector3i.UP*2,3)
	check(not ROOM.collect(store,b,4,4,16,allow).has(a),"descending low roof admitted")
	check(ROOM.collect(store,b,4,4,1,allow).size()==1,"room budget exceeded")
	print("PHASE5G STRATUM: ",failures," failures")
	quit(0 if failures==0 else 1)
