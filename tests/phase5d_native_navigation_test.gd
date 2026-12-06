extends SceneTree
const STORE=preload("res://scripts/world/voxel_section_store.gd")
const NAV=preload("res://scripts/world/voxel_section_navigation.gd")
var failures:=0

func check(ok:bool,message:String)->void:
	if not ok:
		failures+=1
		push_error("PHASE5D NAV: "+message)

func _initialize()->void:
	var store:=STORE.new()
	# Signed horizontal seam and vertical headroom seam at Y=16.
	# Everything else is rock, so the only route is the actual corridor.
	for sy:int in [0,1]:
		for sx:int in [-2,-1]:
			store.set_generated_uniform(Vector3i(sx,sy,0),3)
	var a:=Vector3i(-17,14,1)
	var b:=Vector3i(-16,15,1)
	var c:=Vector3i(-15,15,1)
	for p:Vector3i in [a,a+Vector3i.UP,a+Vector3i.UP*2,b,b+Vector3i.UP,c,c+Vector3i.UP]:
		store.set_edit(p,STORE.AIR)
	var nav:=NAV.new()
	var allow:=func(_p:Vector3i)->bool: return true
	check(nav.transition(store,a,b,allow) and nav.transition(store,b,a,allow),"valid signed seam stair rejected")
	check(nav.route(store,a,c,allow,4096,allow)==[a,b,c],"connected ascending route wrong")
	check(nav.route(store,c,a,allow,4096,allow)==[c,b,a],"connected descending route wrong")
	check(nav.route_local(store,a,c,allow,100000,allow)==[a,b,c],"NPC route wrong")
	check(nav.route_to_any(store,a,{b:true,c:true},allow,4096,allow)==[a,b],"multi-goal perimeter not nearest")
	check(nav.route_to_any(store,a,{a:true},allow,4096,allow)==[a],"same-cell goal lost")
	var upper_clearance:=a+Vector3i.UP*2
	var unavailable:=func(p:Vector3i)->bool: return p!=upper_clearance
	check(not nav.transition(store,a,b,unavailable) and not nav.transition(store,b,a,unavailable),"unready upper seam admitted")
	check(nav.route(store,a,c,allow,4096,unavailable).is_empty(),"player route bypassed clearance")
	check(nav.route_local(store,c,a,allow,100000,unavailable).is_empty(),"NPC route bypassed clearance")
	store.set_edit(upper_clearance,3)
	check(nav.walkable(store,a) and nav.walkable(store,b),"fixture floor damaged")
	check(not nav.transition(store,a,b) and not nav.transition(store,b,a),"low overhang accepted")
	store.set_edit(upper_clearance,0)
	store.set_edit(b,3)
	check(nav.route(store,a,c).is_empty(),"construction did not invalidate route")
	store.set_edit(b,0)
	check(nav.route(store,a,c)==[a,b,c],"excavation did not restore route")
	store.set_edit(b+Vector3i.DOWN,0)
	check(not nav.walkable(store,b) and not nav.transition(store,a,b),"missing support admitted at the original floor")
	store.set_edit(b+Vector3i.DOWN,3)
	store.remove_generated(Vector3i(-2,1,0))
	check(not nav.transition(store,a,b),"generated-only or absent vertical section accepted")
	check(not nav.transition(store,a,c),"non-cardinal leap admitted")
	print("PHASE5D NAV: ",failures," failures")
	quit(0 if failures==0 else 1)
