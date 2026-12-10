extends SceneTree
const DATA=preload("res://scripts/world/expansion_terrain_data.gd")
const ACCESS=preload("res://scripts/world/continental_settlement_access.gd")
const STORE=preload("res://scripts/world/voxel_section_store.gd")
var failures:=0

func check(ok:bool,message:String)->void:
	if not ok:
		failures+=1
		push_error("PHASE5E ACCESS: "+message)

func _initialize()->void:
	var source:=DATA.new(64012,DATA.UNDERGROUND_PROFILE)
	source.legacy_ocean_half=384
	source.camps_enabled=true
	var site=source.underground_site
	if not site.build(64012,func(x:int,z:int)->int: return int(source.column(x,z).height)):
		check(false,"original city generation failed")
		quit(1)
		return
	var old_plan:int=site.plan.hash()
	var old_patches:int=site.patches.hash()
	var access:=ACCESS.new().build(source)
	check(not access.is_empty(),"settlement manifest unavailable")
	if not access.is_empty():
		check(access.gateway_valid,"gateway has no actual generated support/headroom")
		check(not access.approach.is_empty(),"no connected dry exterior approach; inspect existing slope")
		check(access.invalid_edge<0,"original route incompatible with current step clearance at index %d" % access.invalid_edge)
		check(access.keep==site.plan.keep and access.gateway==site.plan.gateway,"settlement identity changed")
		check(access.route.back()==site.plan.keep,"route lost original keep")
		check(access.marker_failures.is_empty(),"original inhabitant floor failures: "+str(access.marker_failures))
		# Actual blocked approach from the fifth live CI run.
		check(ACCESS.approach_conflicts(access,Vector3(730.5,40,723.5),1.15),"known resource obstruction not reserved")
		for foot:Vector3i in access.approach:
			check(ACCESS.approach_conflicts(access,Vector3(foot)+Vector3(0.5,0,0.5),0.0),"exterior route centre not protected")
		check(not ACCESS.approach_conflicts(access,Vector3(1000,40,1000),3.0),"remote ecology excluded")
		check(not ACCESS.approach_conflicts({},Vector3(730,40,723),3.0),"unpublished access excluded ecology")
		# A short synthetic segment verifies radius and swept corridor
		# without depending on the direction of the real seeded approach.
		var segment:Dictionary={"gateway_valid":true,"invalid_edge":-1,"approach":[Vector3i(0,4,0),Vector3i(1,5,0)]}
		check(ACCESS.approach_conflicts(segment,Vector3(1,4,1.5),0.5),"capsule edge not protected")
		check(not ACCESS.approach_conflicts(segment,Vector3(1,4,2.5),0.5),"unrelated scenery excluded")
		for i:int in range(0,access.route.size(),7):
			var p:Vector3i=access.route[i]
			var at:=Vector3(p)+Vector3(0.5,0,0.5)
			var index:=ACCESS.near_index(access,at)
			check(index>=0 and access.route[index]==p,"logical stratum alias or missing route index")
			var prefetch:=ACCESS.prefetch(access,at,8)
			check(prefetch.size()<=8,"prefetch exceeded bound")
			if access.invalid_edge<0:
				var section:=STORE.section_of(p)
				check(prefetch.has(STORE.section_key(section.x,section.y,section.z)),"current route floor section omitted")
			check(ACCESS.prefetch(access,at,1).size()<=1,"remaining capacity ignored")
		check(ACCESS.prefetch(access,Vector3(-1000,100,-1000)).is_empty(),"remote prefetch leaked")
		check(ACCESS.prefetch(access,Vector3.INF).is_empty(),"invalid focus admitted")
	check(site.plan.hash()==old_plan and site.patches.hash()==old_patches,"access validation changed generator or population plan")
	print("PHASE5E ACCESS: ",failures," failures")
	quit(0 if failures==0 else 1)
