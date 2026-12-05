extends SceneTree
const POLICY=preload("res://scripts/world/regional_relocation_policy.gd")
const STORE=POLICY.STORE
var failures:=0

func check(ok:bool,message:String)->void:
	if not ok:
		failures+=1
		push_error("REGIONAL RELOCATION: "+message)

func _initialize()->void:
	var source:=Vector3(290.5,14.05,-186.5)
	var occupied:=Vector3i(18,0,-12)
	var source_sections:Dictionary={STORE.section_key(18,0,-12):occupied}
	check(POLICY.classify(source,[512,0,512],source_sections,true)==POLICY.RETAIN,"Compatible cross-origin arrival lost source retention")
	check(POLICY.classify(source,[16384,0,16384],source_sections,true)==POLICY.STAGE_HOME,"Incompatible owned departure bypassed verified staging")
	check(POLICY.classify(source,[16384,0,16384],source_sections,false)==POLICY.LEGACY_DISTANT,"Legacy distant path changed unexpectedly")
	check(POLICY.classify(Vector3.INF,[0,0,0],{},true)==POLICY.REJECT,"Invalid source admitted")
	check(POLICY.classify(source,[0,0,0],{"bad":occupied},true)==POLICY.REJECT,"Invalid section identity admitted")
	check(POLICY.position_fits(Vector3(-8192,0,0),[0,0,0]),"Signed precision boundary rejected")
	check(not POLICY.position_fits(Vector3(-8193,0,0),[0,0,0]),"Out-of-frame position admitted")
	var destination:=Vector3i(40,2,40)
	var target:Dictionary={STORE.section_key(40,2,40):destination}
	var both:=POLICY.combined(source_sections,target,source_sections,2)
	check(both.get("sections",{}).size()==2,"Shared reservations double counted")
	check(POLICY.combined(source_sections,target,{},1).is_empty(),"Budget overcommit admitted")
	check(POLICY.combined(source_sections,{"bad":destination},{},32).is_empty(),"Malformed target identity admitted")
	var full:Dictionary={}
	for x:int in range(32):
		var section:=Vector3i(x,0,0)
		full[STORE.section_key(x,0,0)]=section
	check(POLICY.combined({},full,{},32).get("sections",{}).size()==32,"Exact cap rejected")
	check(POLICY.combined(source_sections,full,{},32).is_empty(),"Occupied source displaced to fit cap")
	print("REGIONAL RELOCATION POLICY: ",failures," failures")
	quit(0 if failures==0 else 1)
