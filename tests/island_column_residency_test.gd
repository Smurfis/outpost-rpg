extends SceneTree
const M=preload("res://scripts/world/island_column_residency.gd")
const BARRIERS=preload("res://scripts/world/island_column_barriers.gd")
const LEDGER=M.LEDGER
const RES=LEDGER.RESERVATIONS
const A:=Rect2i(240,-192,48,48)
const B:=Rect2i(288,-192,48,48)
var failures:=0

func _initialize()->void:
	call_deferred("_run")

func check(ok:bool,message:String)->void:
	if not ok:
		failures+=1
		push_error("COLUMN RESIDENCY: "+message)

static func ledger()->Dictionary:
	var id:="fractal_physical_goblin_mine_1_64012"
	return LEDGER.from_record({"version":2,"surface_trial":1,"world_seed":64012,"site_id":id,"cycle":0,"layout_seed":RES.REGISTRY.cycle_seed(64012,id,0,"initial"),"generator_version":RES.REGISTRY.GENERATOR_VERSION,"topology_digest":RES.topology_digest({"floors":{},"ceilings":{}}),"roads_digest":RES.roads_digest({}),"areas":[[240,-192],[288,-192]]})

static func coverage(area:Rect2i)->Array[Vector3i]:
	var result:Array[Vector3i]=[]
	for x:int in range(area.position.x/16,area.end.x/16):
		for z:int in range(area.position.y/16,area.end.y/16):
			for y:int in range(-1,2):
				result.append(Vector3i(x,y,z))
	return result

func _run()->void:
	var record:=ledger()
	var catalogue:Dictionary={LEDGER.area_key(A):coverage(A),LEDGER.area_key(B):coverage(B)}
	var model:=M.new()
	check(model.configure(record,catalogue),"Two 27-section areas rejected at 32 resident cap")
	if model.columns.size()!=18: quit(1); return
	var damaged:=catalogue.duplicate(true)
	damaged[LEDGER.area_key(A)].remove_at(1)
	check(not M.new().configure(record,damaged),"Incomplete vertical column accepted")
	var west:=Vector2i(17,-12)
	var east:=Vector2i(18,-12)
	var at:=Vector3(287.6,8,-186)
	var to:=Vector3(288.4,8,-186)
	var sweep:=model.swept_sections(at,to,0.4)
	check(sweep.get("sections",{}).size()==2,"Swept seam omitted one owner")
	var exterior:=Vector3i(4,0,4)
	var external:Dictionary={M.key(exterior):exterior}
	var plan:=model.plan(west,Vector2.RIGHT,sweep.sections,external,2)
	check(not plan.is_empty() and plan.sections.size()<=32 and plan.columns.has(west) and plan.columns.has(east),"Bounded seam plan omitted required columns")
	check(model.plan(west,Vector2.RIGHT,sweep.sections,external,2)==plan,"Nondeterministic plan")
	var impossible:Dictionary={}
	for i:int in range(32):
		var s:=Vector3i(i,0,0)
		impossible[M.key(s)]=s
	check(model.plan(west,Vector2.RIGHT,sweep.sections,impossible,2).is_empty(),"Mandatory budget overflow accepted")
	var yes_col:=func(_col:Vector2i)->bool: return true
	var no_col:=func(_col:Vector2i)->bool: return false
	var yes:=func()->bool: return true
	var yes_section:=func(_section:Vector3i)->bool: return true
	var no_section:=func(_section:Vector3i)->bool: return false
	check(model.begin_load(west,external,yes_col) and model.begin_load(east,external,yes_col),"Adjacent column pins failed")
	check(model.pins().size()==6,"Whole-area pinning leaked into column mode")
	check(not model.motion_ready(at,to,0.4,yes_section),"Loading column admitted motion")
	check(not model.begin_open(west,1,yes,yes_col,no_section,yes_col),"Missing collider allowed opening")
	check(model.begin_open(west,1,yes,yes_col,yes_section,yes_col),"West opening failed")
	check(not model.finish_open(west,1,yes,yes_col,yes_section,yes_col),"Unsynchronized removal admitted")
	check(model.finish_open(west,2,yes,yes_col,yes_section,yes_col),"West finish failed")
	check(not model.motion_ready(at,to,0.4,yes_section),"Half seam admitted")
	check(model.begin_open(east,2,yes,yes_col,yes_section,yes_col) and model.finish_open(east,3,yes,yes_col,yes_section,yes_col),"East opening failed")
	check(model.motion_ready(at,to,0.4,yes_section),"Both native columns failed seam admission")
	check(not model.motion_ready(Vector3(287.6,48,-186),Vector3(288.4,48,-186),0.4,yes_section),"Out-of-catalogue vertical movement admitted")
	check(model.edit_halo_ready(Vector3i(287,8,-186),yes_section),"Cross-owner edit halo not ready")
	var protect:Dictionary={M.key(Vector3i(18,0,-12)):Vector3i(18,0,-12)}
	check(not model.begin_close(east,3,protect,yes_col,yes_col),"Occupied floor began closure")
	check(not model.begin_close(east,3,{},no_col,yes_col),"Actor-clearance veto ignored")
	check(not model.begin_close(east,3,{},yes_col,no_col) and model.pins().size()==6,"Failed barrier install released pins")
	check(not model.motion_ready(at,to,0.4,yes_section),"Closing column admitted movement")
	check(model.begin_close(east,4,{},yes_col,yes_col),"Barrier retry failed")
	check(not model.finish_close(east,4,{},yes_col,yes_col),"Same-frame eviction allowed")
	check(not model.finish_close(east,5,protect,yes_col,yes_col),"New actor pin ignored")
	check(model.finish_close(east,5,{},yes_col,yes_col) and model.pins().size()==3,"Synchronized closure released wrong pins")
	check(LEDGER.owns(model.ledger,288,-186),"Eviction removed ownership")

	# Exercise actual Godot collision shapes, including shared boundaries.
	var walls:=BARRIERS.new()
	root.add_child(walls)
	check(walls.configure(model.columns),"Barrier catalogue rejected")
	check(walls.stats().wall_shapes==45,"Adjacent closed columns did not share edges")
	await physics_frame
	await physics_frame
	check(walls.barrier_ready(west) and walls.barrier_ready(east),"Barrier synchronization failed")
	var ray:=PhysicsRayQueryParameters3D.create(Vector3(287,100,-186),Vector3(289,100,-186),1)
	check(not root.world_3d.direct_space_state.intersect_ray(ray).is_empty(),"Initial seam wall missing")
	check(walls.remove(west) and not walls.absent(west),"West barrier claim not removed correctly")
	await physics_frame
	await physics_frame
	check(walls.absent(west) and not root.world_3d.direct_space_state.intersect_ray(ray).is_empty(),"West release removed east's wall")
	check(walls.remove(east),"East release failed")
	await physics_frame
	await physics_frame
	check(walls.absent(east) and root.world_3d.direct_space_state.intersect_ray(ray).is_empty(),"Open seam retains physical wall")
	check(walls.install(east) and not walls.barrier_ready(east),"Closure incorrectly synchronized immediately")
	await physics_frame
	await physics_frame
	check(walls.barrier_ready(east) and not root.world_3d.direct_space_state.intersect_ray(ray).is_empty(),"Closed seam failed to restore collision")
	walls.queue_free()
	print("BOUNDED COLUMN RESIDENCY: ",failures," failures")
	quit(0 if failures==0 else 1)
