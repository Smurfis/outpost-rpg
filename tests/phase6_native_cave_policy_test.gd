extends SceneTree
## Source and durable-policy regression. Positive disk case uses the
## disposable debug permit; not proof of live population/water acceptance.
const DATA=preload("res://scripts/world/fractal_archipelago_data.gd")
const SNAP=preload("res://scripts/world/island_section_snapshot.gd")
const PROOF=preload("res://scripts/world/island_regional_topology.gd")
const CANDIDATE=preload("res://scripts/world/island_cave_ownership_candidate.gd")
const LEDGER=preload("res://scripts/world/island_ownership_ledger.gd")
const PROGRESS=preload("res://scripts/world/continental_progress.gd")
const ACTIVATION=preload("res://scripts/world/island_cave_activation.gd")
const RES=LEDGER.RESERVATIONS
var failures:=0

func check(ok:bool,message:String)->void:
	if not ok:
		failures+=1
		push_error("PHASE6 CAVE POLICY: "+message)

func _initialize()->void:
	var source:=DATA.new(RES.WORLD_SEED,true)
	var site:="fractal_physical_goblin_mine_1_%d"%RES.WORLD_SEED
	var cycle_seed:int=RES.REGISTRY.cycle_seed(RES.WORLD_SEED,site,0,"initial")
	if not source.caves.carve_mine(source,cycle_seed):
		check(false,"seeded renewing mine missing")
		quit(1)
		return
	var mine:Dictionary={}
	var center:Vector2i=source.islands[0].center
	for cell:Vector2i in source.caves.floors:
		if cell.distance_to(center)<60.0: mine[cell]=source.caves.floors[cell]
	if not source.caves.install_natural(source,mine,null):
		check(false,"original natural network missing")
		quit(1)
		return
	var binding:Dictionary={"world_seed":RES.WORLD_SEED,"site_id":site,"cycle":0,"layout_seed":cycle_seed,"caves":SNAP.capture_caves(source)}
	var private_source:=DATA.new(RES.WORLD_SEED,true)
	if not SNAP.apply_caves(private_source,binding.caves):
		check(false,"private source snapshot failed")
		quit(1)
		return
	var areas:Dictionary={}
	for cell:Vector2i in source.caves.natural.floors:
		var corner:=Vector2i(floori(float(cell.x)/48.0)*48,floori(float(cell.y)/48.0)*48)
		areas[corner]=true
	var candidate:Dictionary={}
	var proof:Dictionary={}
	var area:=Rect2i()
	for corner:Vector2i in areas:
		var test_area:=Rect2i(corner,Vector2i(48,48))
		var test_plan:=CANDIDATE.describe(source,test_area,mine,binding,32)
		var test_proof:=PROOF.describe_cave(source,test_area)
		if not test_plan.is_empty() and not test_proof.is_empty() and PROOF.renewal_clear([test_area],mine):
			candidate=test_plan
			proof=test_proof
			area=test_area
			break
	if candidate.is_empty():
		check(false,"no original natural cave fits dry apron and 32-section policy; inspect actual seed, do not relax silently")
		quit(1)
		return
	check(PROOF.matches(private_source,proof),"private snapshot cave proof differs")
	check(PROOF.decode(JSON.parse_string(JSON.stringify(proof)))==proof,"cave receipt JSON roundtrip")
	var plain:=PROOF.describe(source,area)
	check(plain.digest!=proof.digest,"surface and cave receipt digest collide")
	var renamed:=plain.duplicate(true)
	renamed.version=2
	renamed["kind"]="dry_natural_cave"
	check(not PROOF.matches(source,renamed),"renamed surface proof admitted as cave")
	var altered:=proof.duplicate(true)
	altered.kind="wet_cave"
	check(PROOF.decode(altered).is_empty(),"unknown cave policy accepted")
	var changed_cell:Vector2i=candidate.floors.keys()[0]
	var old_floor:int=private_source.caves.floors[changed_cell]
	private_source.caves.floors[changed_cell]=int(floor(DATA.SEA_LEVEL))
	check(not PROOF.matches(private_source,proof),"wet modified source admitted")
	private_source.caves.floors[changed_cell]=old_floor
	check(PROOF.matches(private_source,proof),"restored source proof rejected")
	var surface:=Rect2i(288,-192,48,48)
	var old:Dictionary={"version":2,"surface_trial":1,"world_seed":RES.WORLD_SEED,"site_id":site,"cycle":0,"layout_seed":cycle_seed,"generator_version":RES.REGISTRY.GENERATOR_VERSION,"topology_digest":RES.topology_digest(binding.caves),"roads_digest":RES.roads_digest(source.planned_roads),"areas":[[surface.position.x,surface.position.y]]}
	var migrated:=PROOF.migrate_record(source,old,binding)
	if migrated.is_empty():
		check(false,"legacy surface migration failed")
		quit(1)
		return
	var ledger:=LEDGER.from_record(migrated)
	check(PROOF.propose_scoped_add(source,private_source,migrated,binding,area).is_empty(),"natural cave accepted by surface proposal")
	var blocked:=mine.duplicate()
	blocked[area.position-Vector2i(1,0)]=0
	check(PROOF.propose_cave_add(source,private_source,migrated,binding,area,blocked).is_empty(),"mine apron conflict admitted")
	var next:=PROOF.propose_cave_add(source,private_source,migrated,binding,area,mine)
	if next.is_empty():
		check(false,"prospective cave ledger missing")
		quit(1)
		return
	var record:=LEDGER.to_record(next)
	check(LEDGER.transition_valid(ledger,next),"canonical cave append rejected structurally")
	check(RES.has_cave_receipts(record) and RES.cave_area_at(record,area.position.x,area.position.y),"persisted cave kind missing")
	check(not RES.cave_area_at(record,surface.position.x,surface.position.y),"surface owner misclassified")
	check(PROOF.matches_record(private_source,record,binding),"full prospective source check failed")
	check(LEDGER.digest(LEDGER.from_record(JSON.parse_string(JSON.stringify(record))))==LEDGER.digest(next),"cave ledger digest changed across JSON")
	var path:="user://phase6-cave-policy.json"
	if FileAccess.file_exists(path) or FileAccess.file_exists(path+".bak") or PROGRESS.ownership_pending_or_committed(path):
		check(false,"use fresh isolated test slot")
		quit(1)
		return
	OS.set_environment("OUTPOST_MULTI_OWNER_ACQUIRE","1")
	OS.set_environment("OUTPOST_REGIONAL_OWNER_MIGRATION","1")
	var payload:Dictionary={"version":5,"inventory":{"iron":3},"player_voxel_edits":[[18,0,-12,17,3]],"island_ownership":old}
	if not PROGRESS.save_progress(path,payload,true,true):
		check(false,"initial surface transaction failed")
		quit(1)
		return
	if PROGRESS.migrate_regional_owner(path,old,source,binding).is_empty():
		check(false,"actual migration transaction failed")
		quit(1)
		return
	var before:=FileAccess.get_file_as_string(path)
	var sidecars:=PROGRESS.extension_files(path)
	sidecars.sort()
	payload.island_ownership=record
	check(not PROGRESS.save_progress(path,payload,true,true,source,binding),"unaccepted cave durable publication admitted")
	var surface_bypass:=LEDGER.propose_scoped_add(ledger,plain)
	check(not surface_bypass.is_empty(),"fixture could not construct structurally valid surface bypass")
	payload.island_ownership=LEDGER.to_record(surface_bypass)
	check(not PROGRESS.save_progress(path,payload,true,true,source,binding),"surface-labelled cave bypass reached durable writer")
	var after:=PROGRESS.extension_files(path)
	after.sort()
	check(sidecars==after and FileAccess.get_file_as_string(path)==before,"rejected cave publication modified checkpoint/chain")
	check(LEDGER.digest(LEDGER.from_record(PROGRESS.load_progress(path,false).get("island_ownership")))==LEDGER.digest(ledger),"original surface checkpoint no longer readable")
	# Exercise the actual existing scoped writer with an explicit debug
	# permit on this isolated fixture slot. Never overwrite a real permit.
	if FileAccess.file_exists(ACTIVATION.PERMIT_PATH) or not OS.is_debug_build():
		check(false,"positive preview fixture needs fresh isolated debug user data")
		quit(1)
		return
	var flags:Array[String]=["OUTPOST_DURABLE_CAVE_PREVIEW","OUTPOST_MULTI_OWNER_STREAMING","OUTPOST_NATIVE_CAVE_PRESENTATION","OUTPOST_CAVE_OWNER_CANDIDATE"]
	var old_flags:Dictionary={}
	for flag:String in flags: old_flags[flag]=OS.get_environment(flag)
	# A valid ordinary multi-owner ledger is separately gated from
	# cave activation. This is a boot-policy test, not a source proof.
	OS.set_environment("OUTPOST_MULTI_OWNER_STREAMING","0")
	check(ACTIVATION.boot_allowed(migrated),"single-owner recovery blocked without multi-owner flag")
	check(not ACTIVATION.boot_allowed(LEDGER.to_record(surface_bypass)),"ordinary multi-owner boot admitted without column flag")
	check(not ACTIVATION.boot_allowed(record),"cave boot admitted without column flag")
	for flag:String in flags:
		OS.set_environment(flag,"1")
	payload.island_ownership=record
	var auth:Dictionary={"previous":LEDGER.digest(ledger),"next":LEDGER.digest(next),"receipt":proof,"source":source,"mine":mine}
	check(ACTIVATION.boot_allowed(LEDGER.to_record(surface_bypass)),"ordinary multi-owner boot requires cave permit")
	check(not ACTIVATION.boot_allowed(record),"cave boot admitted without permit")
	check(not PROGRESS.save_progress(path,payload,true,true,private_source,binding,auth),"missing disposable permit accepted")
	var permit:=FileAccess.open(ACTIVATION.PERMIT_PATH,FileAccess.WRITE)
	if permit==null:
		check(false,"cannot create isolated permit")
		quit(1)
		return
	permit.store_string(ACTIVATION.PERMIT_TEXT)
	permit.close()
	check(ACTIVATION.enabled() and ACTIVATION.boot_allowed(record),"explicit preview permit not enabled")
	check(ACTIVATION.record_ready(source,record,binding,mine),"original source recovery proof rejected")
	check(ACTIVATION.record_ready(private_source,record,binding,mine),"private recovery proof rejected")
	check(not ACTIVATION.record_ready(source,record,binding,blocked),"mine conflict recovery admitted")
	var stale:=auth.duplicate()
	stale.next="stale"
	check(not PROGRESS.save_progress(path,payload,true,true,private_source,binding,stale),"stale authorization accepted")
	check(not PROGRESS.save_progress(path,payload,true,true,private_source,binding),"permit alone bypassed proposal proof")
	check(FileAccess.get_file_as_string(path)==before,"rejected preview changed checkpoint")
	var committed:=PROGRESS.save_progress(path,payload,true,true,private_source,binding,auth)
	check(committed,"authorized dry cave append rejected")
	if committed:
		var restored:=PROGRESS.load_progress(path)
		check(LEDGER.digest(LEDGER.from_record(restored.get("island_ownership")))==LEDGER.digest(next),"committed cave receipt lost")
		check(restored.get("inventory",{}).get("iron")==3 and restored.get("player_voxel_edits")==payload.player_voxel_edits,"inventory or edit pages lost")
		# Simulate interruption after exact checkpoint write but before
		# marker. The actual process-kill suite is still required.
		var marker:=path+".owner.add.scope.%d.commit"%next.areas.size()
		check(DirAccess.remove_absolute(ProjectSettings.globalize_path(marker))==OK,"could not simulate missing marker")
		var replayed:=PROGRESS.load_progress(path)
		check(LEDGER.digest(LEDGER.from_record(replayed.get("island_ownership")))==LEDGER.digest(next) and FileAccess.file_exists(marker),"exact cave checkpoint recovery failed")
		OS.set_environment("OUTPOST_DURABLE_CAVE_PREVIEW","0")
		check(not ACTIVATION.boot_allowed(record) and not ACTIVATION.record_ready(source,record,binding,mine),"flag-off cave startup admitted")
		check(LEDGER.digest(LEDGER.from_record(PROGRESS.load_progress(path,false).get("island_ownership")))==LEDGER.digest(next),"flag-off disk read downgraded ownership")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(ACTIVATION.PERMIT_PATH))
	for flag:String in flags: OS.set_environment(flag,old_flags[flag])
	print("PHASE6 CAVE POLICY: ",failures," failures")
	quit(0 if failures==0 else 1)
