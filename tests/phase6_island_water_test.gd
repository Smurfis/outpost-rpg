extends SceneTree
const WATER=preload("res://scripts/world/island_native_water.gd")
const STORE=WATER.STORE
var failures:=0
var cells:Dictionary={}
var admitted:Dictionary={}

func check(ok:bool,message:String)->void:
	if not ok:
		failures+=1
		push_error("PHASE6 ISLAND WATER: "+message)

func known(p:Vector3i)->bool:
	return admitted.has(p)

func material(p:Vector3i)->int:
	return int(cells.get(p,STORE.AIR))

func column(x:int,z:int,floor_y:int)->void:
	for y:int in range(-7,3):
		var p:=Vector3i(x,y,z)
		admitted[p]=true
		cells[p]=3 if y<floor_y else STORE.AIR

func _initialize()->void:
	column(0,0,-5)
	column(1,0,-3)
	column(2,0,-2)
	column(3,0,0)
	check(WATER.classify(Vector3(0.5,-3.6,0.5),-5,known,material)==WATER.State.WET,"known open original ocean not wet")
	check(WATER.classify(Vector3(1.5,-2.9,0.5),-3,known,material)==WATER.State.WET,"fractional shallow sea plane lost")
	check(WATER.classify(Vector3(1.5,-2.8,0.5),-3,known,material)==WATER.State.DRY,"above sea classified wet")
	check(WATER.classify(Vector3(0.5,-6,0.5),-5,known,material)==WATER.State.DRY,"solid classified wet")
	admitted.erase(Vector3i(0,-3,0))
	check(WATER.classify(Vector3(0.5,-3.6,0.5),-5,known,material)==WATER.State.UNKNOWN,"missing section treated as dry or wet")
	admitted[Vector3i(0,-3,0)]=true
	cells[Vector3i(0,-3,0)]=3
	check(WATER.classify(Vector3(0.5,-3.6,0.5),-5,known,material)==WATER.State.UNKNOWN,"roofed water assumed open")
	cells[Vector3i(0,-3,0)]=0
	check(WATER.classify(Vector3(0.5,-3.6,0.5),2,known,material)==WATER.State.UNKNOWN,"below-land cave treated as ocean")
	cells[Vector3i(0,-2,0)]=3
	check(WATER.classify(Vector3(0.5,-3.6,0.5),-5,known,material)==WATER.State.UNKNOWN,"covered sea source accepted")
	check(WATER.classify(Vector3(0.5,-8,0.5),-5,known,material)==WATER.State.UNKNOWN,"below bedrock accepted")
	var baseline:float=WATER.SEA-0.78
	check(is_equal_approx(WATER.shore_target(-3.6,Vector2i(1,0),1.05,known,material),-2.84),"shallow landing step lost")
	check(is_equal_approx(WATER.shore_target(-3.0,Vector2i(2,0),1.05,known,material),-1.84),"dry shoreline step lost")
	check(is_equal_approx(WATER.shore_target(-3.6,Vector2i(3,0),1.05,known,material),baseline),"swimmer allowed cliff climb")
	admitted.erase(Vector3i(2,-1,0))
	check(is_equal_approx(WATER.shore_target(-3.0,Vector2i(2,0),1.05,known,material),baseline),"unready headroom permitted shore rise")
	admitted[Vector3i(2,-1,0)]=true
	cells[Vector3i(2,-1,0)]=3
	check(is_equal_approx(WATER.shore_target(-3.0,Vector2i(2,0),1.05,known,material),baseline),"blocked headroom permitted shore rise")
	print("PHASE6 ISLAND WATER: ",failures," failures")
	quit(0 if failures==0 else 1)
