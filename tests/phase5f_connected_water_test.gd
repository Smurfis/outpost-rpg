extends SceneTree
const FLOOD=preload("res://scripts/world/coastal_excavation_flood.gd")
var failures:=0
var air:Dictionary={}
var unknown:Dictionary={}
var flood:=FLOOD.new()

func check(ok:bool,message:String)->void:
	if not ok:
		failures+=1
		push_error("PHASE5F WATER: "+message)

func finish_fill(connected:bool=true)->void:
	flood.begin(Vector2i.ZERO,func(p:Vector3i)->bool:return air.has(p) and not unknown.has(p),func(x:int,z:int)->bool:return x==0 and z==0,connected)
	var steps:=0
	while flood.running and steps<100:
		flood.advance()
		steps+=1
	check(flood.complete and not flood.running,"bounded fill did not finish")

func known(p:Vector3i)->bool:
	return not unknown.has(p)

func _initialize()->void:
	# U-shaped tunnel: from sea, downward, horizontal, then upward.
	for p:Vector3i in [Vector3i(0,-3,0),Vector3i(0,-4,0),Vector3i(0,-5,0),Vector3i(1,-5,0),Vector3i(2,-5,0),Vector3i(2,-4,0),Vector3i(2,-3,0)]:
		air[p]=true
	var breach:=Vector3i(1,-5,0)
	var chamber:=Vector3i(2,-3,0)
	finish_fill(false)
	check(not flood.wet.has(chamber),"legacy downward-only flow changed")
	finish_fill()
	check(flood.wet.has(chamber),"connected rising chamber remained dry")
	check(is_equal_approx(flood.cell_height(chamber),0.18),"original sea plane changed")
	check(flood.contains(Vector3(2.5,-2.9,0.5)) and not flood.contains(Vector3(2.5,-2.7,0.5)),"surface/swimming mismatch")
	check(not flood.dry_proven(chamber,known),"wet room certified dry")
	air.erase(breach)
	flood.clear()
	check(not flood.complete and flood.wet.is_empty(),"invalidated wet result retained")
	finish_fill()
	check(not flood.wet.has(chamber) and flood.dry_proven(chamber,known),"reseal did not drain/certify isolated room")
	unknown[breach]=true
	finish_fill()
	check(not flood.dry_proven(chamber,known),"unknown sealed boundary certified dry")
	unknown.clear()
	air[breach]=true
	finish_fill()
	check(flood.wet.has(chamber),"reopened breach not flooded")
	# A dry tunnel crossing the finite window must not certify dryness.
	air.clear()
	for x:int in range(1,10): air[Vector3i(x,-5,0)]=true
	finish_fill()
	check(not flood.dry_proven(Vector3i(2,-5,0),known),"out-of-window dry tunnel certified")
	print("PHASE5F WATER: ",failures," failures")
	quit(0 if failures==0 else 1)
