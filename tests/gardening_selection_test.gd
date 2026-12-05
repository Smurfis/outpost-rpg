extends SceneTree
const SELECT=preload("res://scripts/interaction/gardening_selection.gd")
var failures:=0
func check(ok:bool,message:String)->void:
	if not ok:
		failures+=1
		push_error("GARDEN SELECTION: "+message)
func _initialize()->void:
	var s:=SELECT.new()
	var a:=Vector3i(-1,4,4)
	var b:=Vector3i(1,5,5)
	var resolve:=func(p:Vector2i)->Vector3i: return Vector3i(p.x,4+int(p.x>0),p.y)
	check(s.begin(SELECT.MOUSE,a),"Mouse begin rejected")
	check(not s.begin(3,b),"Second pointer stole selection")
	check(not s.update(3,b,resolve),"Foreign drag changed selection")
	check(s.update(SELECT.MOUSE,b,resolve) and s.cells.size()==6,"Signed seam and mixed-height rectangle rejected")
	check(not s.release(3,false) and s.owns(SELECT.MOUSE),"Foreign release ended selection")
	check(s.release(SELECT.MOUSE,false) and s.cells.size()==6 and s.pointer==SELECT.NONE,"Release lost selection")
	var previous:=s.generation
	s.cancel()
	check(s.cells.is_empty() and s.generation>previous,"Cancel did not invalidate receipt")
	check(s.begin(3,b) and s.update(3,a,resolve) and s.cells.size()==6,"Reverse touch drag failed")
	s.cancel()
	check(s.owns(3) and s.blocked and s.cells.is_empty(),"Cancel released pointer before actual lift")
	check(s.update(3,b,resolve) and s.cells.is_empty(),"Cancelled pointer resumed selection")
	check(s.release(3,false) and s.pointer==SELECT.NONE and s.cells.is_empty(),"Cancelled release selected ground")
	check(s.begin(5,a) and s.update(5,Vector3i(15,4,15),resolve) and s.cells.is_empty(),"Oversized span accepted")
	check(s.release(5,false),"Oversized release stranded finger")
	var invalid:=func(p:Vector2i)->Variant: return null if p.x==0 else Vector3i(p.x,4,p.y)
	check(s.begin(6,a) and s.update(6,b,invalid) and s.cells.is_empty(),"Unavailable interior clipped instead of rejecting whole rectangle")
	check(s.release(6,true),"Cancelled touch not released")
	check(s.begin(7,null) and s.update(7,b,resolve) and s.cells.is_empty(),"Invalid first cell admitted")
	s.cancel(false)
	check(s.pointer==SELECT.NONE and s.cells.is_empty(),"Focus loss retained gesture")
	print("GARDEN SELECTION: ",failures," failures")
	quit(0 if failures==0 else 1)
