extends SceneTree
const LEDGER=preload("res://scripts/world/island_ownership_ledger.gd")
const RES=LEDGER.RESERVATIONS
const SCHEDULER=preload("res://scripts/world/island_region_recovery_scheduler.gd")
const BASE:=Rect2i(288,-192,48,48)
const EAST:=Rect2i(336,-192,48,48)
const WEST:=Rect2i(240,-192,48,48)
var failures:=0

func check(ok:bool,message:String)->void:
	if not ok:
		failures+=1
		push_error("REGIONAL OWNERSHIP: "+message)

static func record()->Dictionary:
	var id:="fractal_physical_goblin_mine_1_64012"
	return {"version":2,"surface_trial":1,"world_seed":64012,"site_id":id,"cycle":0,"layout_seed":RES.REGISTRY.cycle_seed(64012,id,0,"initial"),"generator_version":RES.REGISTRY.GENERATOR_VERSION,"topology_digest":RES.topology_digest({"floors":{},"ceilings":{}}),"roads_digest":RES.roads_digest({}),"areas":[[288,-192]]}

static func coverage(area:Rect2i,low:int=0,high:int=0)->Array[Vector3i]:
	var sections:Array[Vector3i]=[]
	for x in range(area.position.x>>4,area.end.x>>4):
		for z in range(area.position.y>>4,area.end.y>>4):
			for y in range(low,high+1):
				sections.append(Vector3i(x,y,z))
	return sections

func _initialize()->void:
	var first:=LEDGER.from_record(record())
	check(not first.is_empty(),"Legacy first surface owner did not migrate")
	if first.is_empty(): quit(1); return
	var second:=LEDGER.propose_add(first,EAST)
	var third:=LEDGER.propose_add(second,WEST)
	check(LEDGER.transition_valid(first,second) and LEDGER.transition_valid(second,third),"Independent adjacent acquisitions rejected")
	check(not LEDGER.transition_valid(first,third) and not LEDGER.transition_valid(second,first),"Skipped or removed owner accepted")
	check(LEDGER.propose_add(first,BASE).is_empty(),"Duplicate owner accepted")
	check(LEDGER.propose_add(first,Rect2i(289,-192,48,48)).is_empty(),"Misaligned owner accepted")
	check(LEDGER.propose_add(first,Rect2i(0,0,48,48)).is_empty(),"Protected home owner accepted")
	check(LEDGER.propose_add(first,Rect2i(384,-192,48,48)).is_empty(),"Out-of-world owner accepted")
	var bad:=LEDGER.to_record(first)
	bad.surface_trial=0
	check(LEDGER.from_record(bad).is_empty(),"Unsupported acquisition policy accepted")
	if second.is_empty() or third.is_empty(): quit(1); return
	var reordered:=LEDGER.to_record(third)
	reordered.areas.reverse()
	check(LEDGER.digest(LEDGER.from_record(reordered))==LEDGER.digest(third),"Area order changed durable identity")
	var json_copy:Variant=JSON.parse_string(JSON.stringify(third))
	check(LEDGER.digest(json_copy)==LEDGER.digest(third),"JSON round-trip changed identity")
	var changed:=second.duplicate(true)
	changed.binding.roads_digest="f".repeat(64)
	check(not LEDGER.transition_valid(first,changed),"Topology mutation accepted")
	check(LEDGER.owns(second,335,-145) and LEDGER.owns(second,336,-145) and not LEDGER.owns(first,336,-145),"Signed ownership seam incorrect")
	var checkpoint:Dictionary={"version":6,"inventory":{"stone":3},"player_voxel_region_manifest":{"version":"1","pages":[]},"island_ownership":LEDGER.to_record(second)}
	var intent:=LEDGER.make_intent(first,second,JSON.stringify(checkpoint))
	check(not LEDGER.validate_intent(intent,first).is_empty(),"Valid transition envelope rejected")
	var damaged:=intent.duplicate(true)
	damaged.checkpoint+=" "
	check(LEDGER.validate_intent(damaged,first).is_empty(),"Modified checkpoint bytes accepted")
	check(LEDGER.validate_intent(intent,second).is_empty(),"Replay against wrong predecessor accepted")

	var scheduler:=SCHEDULER.new()
	check(scheduler.configure(first,32),"Scheduler configuration failed")
	check(scheduler.accept_durable_add(second),"Durable second area rejected")
	check(scheduler.reserved_sections().is_empty(),"Restart retained runtime pins")
	var a:=coverage(BASE)
	var b:=coverage(EAST)
	var missing:=a.duplicate()
	missing.pop_back()
	check(scheduler.begin(BASE,missing,{})<0,"Incomplete footprint admitted")
	var duplicate:=a.duplicate()
	duplicate[0]=duplicate[1]
	check(scheduler.begin(BASE,duplicate,{})<0,"Duplicate section admitted")
	var complete_a:=coverage(BASE,0,1)
	var complete_b:=coverage(EAST,0,1)
	var ticket_a:=scheduler.begin(BASE,complete_a,{})
	check(ticket_a>0,"Complete footprint did not enter preparation")
	check(scheduler.begin(EAST,complete_b,{})<0,"Two 18-section regions exceeded existing 32-section budget")
	var topology:=func()->bool: return true
	var safe:=func(_area:Rect2i)->bool: return true
	var blocked:=func(_area:Rect2i)->bool: return false
	var ready:=func(_section:Vector3i)->bool: return true
	var not_ready:=func(_section:Vector3i)->bool: return false
	check(not scheduler.mark_released(BASE,ticket_a,topology,blocked,safe,ready,safe),"Missing edit pages released barrier")
	check(not scheduler.mark_released(BASE,ticket_a,topology,safe,blocked,ready,safe),"Actor clearance bypassed")
	check(not scheduler.mark_released(BASE,ticket_a,topology,safe,safe,not_ready,safe),"Missing native collider released barrier")
	check(scheduler.cancel_preparation(BASE,ticket_a),"Interrupted preparation could not be cancelled")
	check(scheduler.reserved_sections().is_empty() and LEDGER.owns(scheduler.ledger,288,-192),"Cancellation erased ownership or retained pins")
	var retry:=scheduler.begin(BASE,a,{})
	check(retry>ticket_a and not scheduler.mark_released(BASE,ticket_a,topology,safe,safe,ready,safe),"Stale release ticket accepted")
	check(not scheduler.mark_released(BASE,retry,topology,safe,safe,ready,blocked),"Failed barrier removal admitted region")
	check(scheduler.mark_released(BASE,retry,topology,safe,safe,ready,safe),"Full region release rejected")
	var seam:=Vector3i(335,5,-180)
	check(not scheduler.edit_halo_ready(seam,ready),"One-sided seam edit admitted")
	var ticket_b:=scheduler.begin(EAST,b,{})
	check(ticket_b>0 and scheduler.mark_released(EAST,ticket_b,topology,safe,safe,ready,safe),"Second independent region could not become ready")
	check(scheduler.edit_halo_ready(seam,ready) and scheduler.edit_halo_ready(seam+Vector3i.RIGHT,ready),"Ready cross-owner seam rejected")
	check(not scheduler.edit_halo_ready(Vector3i(335,15,-180),ready),"Unready vertical neighbour admitted")
	var missing_section:=func(section:Vector3i)->bool: return section.x!=21
	check(not scheduler.edit_halo_ready(seam,missing_section),"Live seam collider loss ignored")
	check(not scheduler.begin_retirement(EAST,blocked),"Occupied region began retirement")
	check(scheduler.begin_retirement(EAST,safe),"Safe retirement rejected")
	check(not scheduler.edit_halo_ready(seam,ready),"Retiring area remained editable")
	check(not scheduler.finish_retirement(EAST,blocked,safe) and scheduler.reserved_sections().size()==18,"Pins released before barrier restoration")
	check(scheduler.finish_retirement(EAST,safe,safe) and scheduler.reserved_sections().size()==9,"Retirement did not release only its own pins")
	check(LEDGER.owns(scheduler.ledger,336,-180),"Retirement erased durable ownership")
	var restarted:=SCHEDULER.new()
	check(restarted.configure(scheduler.ledger,32) and not restarted.edit_halo_ready(seam,ready) and restarted.reserved_sections().is_empty(),"Restart admitted unverified collision")
	print("REGIONAL OWNERSHIP FOUNDATION: ",failures," failures")
	quit(0 if failures==0 else 1)
