extends SceneTree
const DATA=preload("res://scripts/world/fractal_archipelago_data.gd")
const SNAPSHOT=preload("res://scripts/world/island_section_snapshot.gd")
const PROOF=preload("res://scripts/world/island_regional_topology.gd")
const RES=preload("res://scripts/world/island_ownership_reservations.gd")
var failures:=0

func check(ok:bool,message:String)->void:
	if not ok:
		failures+=1
		push_error("PHASE6 REGIONAL: "+message)

func _initialize()->void:
	var seed:=RES.WORLD_SEED
	var site:="fractal_physical_goblin_mine_1_%d"%seed
	var cycle0:int=RES.REGISTRY.cycle_seed(seed,site,0,"initial")
	var cycle1:int=RES.REGISTRY.cycle_seed(seed,site,1,"initial")
	var old:=DATA.new(seed,true)
	var renewed:=DATA.new(seed,true)
	if not old.caves.carve_mine(old,cycle0) or not renewed.caves.carve_mine(renewed,cycle1):
		check(false,"real seeded mine generation failed")
		quit(1)
		return
	var area:=Rect2i(288,-192,48,48)
	var other:=Rect2i(-240,-96,48,48)
	var receipt:=PROOF.describe(old,area)
	check(not receipt.is_empty(),"valid aligned footprint rejected")
	check(PROOF.decode(JSON.parse_string(JSON.stringify(receipt)))==receipt,"JSON roundtrip changed regional identity")
	check(PROOF.matches(renewed,receipt),"unrelated genuine mine renewal changed region")
	var before:=SNAPSHOT.capture_caves(old)
	var after:=SNAPSHOT.capture_caves(renewed)
	var changed:Dictionary={}
	for column:Vector2i in before.floors:
		if before.floors.get(column)!=after.floors.get(column): changed[column]=true
	for column:Vector2i in after.floors:
		if before.floors.get(column)!=after.floors.get(column): changed[column]=true
	check(not changed.is_empty(),"fixture did not actually renew mine topology")
	check(RES.topology_digest(before)!=RES.topology_digest(after),"global cycle topology fixture unchanged")
	check(PROOF.renewal_equivalent(old,renewed,[area,other],changed),"disjoint multi-owner renewal rejected")
	var binding:Dictionary={"world_seed":seed,"site_id":site,"cycle":0,"layout_seed":cycle0,"caves":before}
	var legacy:Dictionary={"version":2,"surface_trial":1,"world_seed":seed,"site_id":site,"cycle":0,"layout_seed":cycle0,"generator_version":RES.REGISTRY.GENERATOR_VERSION,"topology_digest":RES.topology_digest(before),"roads_digest":RES.roads_digest(old.planned_roads),"areas":[[288,-192],[-240,-96]]}
	var migrated:=PROOF.capture_legacy(old,legacy,binding)
	check(migrated.size()==2 and migrated[0].area==[-240,-96],"exact legacy source capture failed or not canonical")
	check(PROOF.matches_owner_set(renewed,legacy,migrated),"complete independently renewed owner set rejected")
	check(not PROOF.matches_owner_set(renewed,legacy,[]),"missing receipt set accepted")
	if migrated.size()==2:
		check(not PROOF.matches_owner_set(renewed,legacy,[migrated[0],migrated[0]]),"duplicate receipt set accepted")
		var broken:Dictionary=migrated[1].duplicate(true)
		broken.digest="0".repeat(64)
		check(not PROOF.matches_owner_set(renewed,legacy,[migrated[0],broken]),"tampered regional receipt accepted")
	check(PROOF.capture_legacy(renewed,legacy,binding).is_empty(),"mismatched historical binding allowed capture")
	var tampered:=legacy.duplicate(true)
	tampered.topology_digest="0".repeat(64)
	check(PROOF.capture_legacy(old,tampered,binding).is_empty(),"tampered old save allowed capture")
	var apron_cell:=area.position-Vector2i(1,0)
	check(not PROOF.renewal_clear([area],{apron_cell:true}),"mesh apron overlap admitted")
	check(not PROOF.renewal_clear([area],{area.position:true}),"owned column overlap admitted")
	check(not PROOF.renewal_clear([area],{"invalid":true}),"malformed changed column admitted")
	# Change a floor in the one-section halo (not in the area itself).
	var floor_y:int=maxi(0,renewed.height_at(apron_cell.x,apron_cell.y)-3)
	renewed.caves.floors[apron_cell]=floor_y
	check(not PROOF.matches(renewed,receipt),"changed halo occupancy accepted")
	check(not PROOF.renewal_equivalent(old,renewed,[area],{}),"unreported regional change accepted")
	# Same generator and cave snapshot but altered original atlas road.
	var atlas:=DATA.new(seed,true)
	SNAPSHOT.apply_caves(atlas,before)
	var road_changed:=false
	for z:int in range(area.position.y,area.end.y):
		for x:int in range(area.position.x,area.end.x):
			if atlas.margin_at(x+0.5,z+0.5)>=5.0 and atlas.top_tile(x,z) not in [5,6]:
				atlas.planned_roads[Vector2i(x,z)]=atlas.height_at(x,z)
				road_changed=true
				break
		if road_changed: break
	check(road_changed and not PROOF.matches(atlas,receipt),"atlas-only change accepted")
	var malformed:=receipt.duplicate(true)
	malformed.apron=0
	check(PROOF.decode(malformed).is_empty(),"weakened apron accepted")
	check(PROOF.describe(old,Rect2i(-48,0,48,48)).is_empty(),"home area accepted")
	check(PROOF.describe(old,Rect2i(289,-192,48,48)).is_empty(),"unaligned owner accepted")
	print("PHASE6 REGIONAL: ",failures," failures")
	quit(0 if failures==0 else 1)
