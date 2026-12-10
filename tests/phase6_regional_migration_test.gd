extends SceneTree
## Actual disk checkpoint/immutable pages and ownership sidecars. No live
## scene acquisition. Test interrupted replay by constructing exact partial
## publication states in isolated fixture slots, not by killing the editor.
const DATA=preload("res://scripts/world/fractal_archipelago_data.gd")
const SNAP=preload("res://scripts/world/island_section_snapshot.gd")
const PROOF=preload("res://scripts/world/island_regional_topology.gd")
const LEDGER=preload("res://scripts/world/island_ownership_ledger.gd")
const PROGRESS=preload("res://scripts/world/continental_progress.gd")
const TRANS=preload("res://scripts/world/island_owner_transition_store.gd")
const RES=LEDGER.RESERVATIONS
var failures:=0

func check(ok:bool,message:String)->void:
	if not ok:
		failures+=1
		push_error("PHASE6 MIGRATION: "+message)

func read_raw(path:String)->Dictionary:
	var data:Variant=JSON.parse_string(FileAccess.get_file_as_string(path))
	return data if data is Dictionary else {}

func same_progress(a:Dictionary,b:Dictionary)->bool:
	var first:=a.duplicate(true)
	var second:=b.duplicate(true)
	first.erase("island_ownership")
	second.erase("island_ownership")
	return first==second

func run_slot(path:String,source,renewed,binding:Dictionary,renewed_binding:Dictionary,multi:bool)->void:
	if FileAccess.file_exists(path) or FileAccess.file_exists(path+".bak") or PROGRESS.ownership_pending_or_committed(path):
		check(false,"use fresh isolated slot: "+path)
		return
	var record:Dictionary={"version":2,"surface_trial":1,"world_seed":binding.world_seed,"site_id":binding.site_id,"cycle":binding.cycle,"layout_seed":binding.layout_seed,"generator_version":RES.REGISTRY.GENERATOR_VERSION,"topology_digest":RES.topology_digest(binding.caves),"roads_digest":RES.roads_digest(source.planned_roads),"areas":[[288,-192]]}
	var payload:Dictionary={"version":5,"inventory":{"stone":7,"gold":123},"equipment":{"tool_mining":"pickaxe"},"construction_tool_condition":{"pickaxe":3},"placed_blocks":[],"block_drops":[],"mainland_surface_cell":["288","4","-191"],"player_voxel_edits":[[18,0,-12,17,3]],"island_ownership":record}
	if not PROGRESS.save_progress(path,payload,true,true):
		check(false,"initial actual owner transaction failed")
		return
	if multi:
		var next:=LEDGER.propose_add(LEDGER.from_record(record),Rect2i(240,-192,48,48))
		record=LEDGER.to_record(next)
		payload.island_ownership=record
		if not PROGRESS.save_progress(path,payload,true,true):
			check(false,"legacy addition transaction failed")
			return
	# Advance ordinary gameplay before migration. Must preserve latest,
	# not the historical acquisition intent's original inventory.
	payload.inventory.stone=11
	if not PROGRESS.save_progress(path,payload,true):
		check(false,"ordinary legacy checkpoint failed")
		return
	var old_bytes:=FileAccess.get_file_as_string(path)
	var old_raw:=read_raw(path)
	var old_ledger:=LEDGER.from_record(record)
	OS.set_environment("OUTPOST_REGIONAL_OWNER_MIGRATION","0")
	check(PROGRESS.migrate_regional_owner(path,record,source,binding).is_empty(),"flag-off migration accepted")
	OS.set_environment("OUTPOST_REGIONAL_OWNER_MIGRATION","1")
	check(PROGRESS.migrate_regional_owner(path,record,renewed,renewed_binding).is_empty(),"mismatched legacy source migrated")
	check(not FileAccess.file_exists(TRANS._scope_intent(path)),"failed migration published intent")
	var scoped:=PROGRESS.migrate_regional_owner(path,record,source,binding)
	if scoped.is_empty():
		check(false,"durable scope migration failed")
		return
	var new_ledger:=LEDGER.from_record(scoped)
	var new_bytes:=FileAccess.get_file_as_string(path)
	var new_raw:=read_raw(path)
	check(LEDGER.migration_valid(old_ledger,new_ledger),"migration changed owner set")
	check(same_progress(old_raw,new_raw),"migration changed non-owner checkpoint fields")
	check(PROOF.matches_record(renewed,scoped,renewed_binding),"independent renewed source rejected")
	check(not PROOF.matches_record(renewed,record,renewed_binding),"legacy global guard weakened")
	check(LEDGER.propose_add(new_ledger,Rect2i(192,-192,48,48)).is_empty(),"unimplemented scoped acquisition admitted")
	check(PROGRESS.migrate_regional_owner(path,record,source,binding).is_empty(),"second migration accepted")
	# Simulate interruption after only backup was published. No marker
	# means the immutable intent must finish the exact same transaction.
	var marker:=TRANS._scope_marker(path)
	var marker_bytes:=FileAccess.get_file_as_string(marker)
	check(DirAccess.remove_absolute(ProjectSettings.globalize_path(marker))==OK,"fixture could not remove marker")
	check(PROGRESS._publish_bytes(path,old_bytes),"fixture could not restore predecessor main")
	check(PROGRESS.load_progress(path,false).get("island_ownership")==scoped,"pending migration did not recover")
	check(FileAccess.get_file_as_string(path)==new_bytes and FileAccess.get_file_as_string(path+".bak")==new_bytes,"recovery changed intended bytes")
	check(FileAccess.get_file_as_string(marker)==marker_bytes,"recovery marker differs")
	# Recovery and ordinary save must not require migration activation.
	OS.set_environment("OUTPOST_REGIONAL_OWNER_MIGRATION","0")
	var later:=PROGRESS.load_progress(path,true)
	check(later.get("player_voxel_edits",[])==[[18,0,-12,17,3]],"edit page lost")
	later.inventory.stone=19
	check(PROGRESS.save_progress(path,later,true),"ordinary scoped checkpoint failed")
	check(int(PROGRESS.load_progress(path,false).get("inventory",{}).get("stone",-1))==19,"marked migration replayed historical inventory")
	check(not PROGRESS.save_progress(path,payload,true),"old format downgrade admitted")
	# A missing marker after subsequent ordinary saves must fail closed,
	# not interpret the old migration intent as a rollback permission.
	check(DirAccess.remove_absolute(ProjectSettings.globalize_path(marker))==OK,"fixture marker removal failed")
	var latest:=FileAccess.get_file_as_string(path)
	check(PROGRESS.load_progress(path,false).is_empty(),"lost marker accepted newer scoped checkpoint")
	check(FileAccess.get_file_as_string(path)==latest,"lost marker rolled back newer progress")
	check(PROGRESS._publish_bytes(marker,marker_bytes),"fixture marker restoration failed")
	check(int(PROGRESS.load_progress(path,false).get("inventory",{}).get("stone",-1))==19,"restored marker failed latest read")
	var unanchored:=path+".unanchored"
	check(PROGRESS._publish_bytes(unanchored,new_bytes),"fixture unanchored write failed")
	check(PROGRESS.load_progress(unanchored,false).is_empty(),"unanchored scoped record accepted")

func _initialize()->void:
	OS.set_environment("OUTPOST_MULTI_OWNER_ACQUIRE","1")
	var source:=DATA.new(RES.WORLD_SEED,true)
	var renewed:=DATA.new(RES.WORLD_SEED,true)
	var site:="fractal_physical_goblin_mine_1_%d"%RES.WORLD_SEED
	var seed0:int=RES.REGISTRY.cycle_seed(RES.WORLD_SEED,site,0,"initial")
	var seed1:int=RES.REGISTRY.cycle_seed(RES.WORLD_SEED,site,1,"initial")
	if not source.caves.carve_mine(source,seed0) or not renewed.caves.carve_mine(renewed,seed1):
		check(false,"real seeded mine generation failed")
		quit(1)
		return
	var binding:Dictionary={"world_seed":RES.WORLD_SEED,"site_id":site,"cycle":0,"layout_seed":seed0,"caves":SNAP.capture_caves(source)}
	var next_binding:Dictionary={"world_seed":RES.WORLD_SEED,"site_id":site,"cycle":1,"layout_seed":seed1,"caves":SNAP.capture_caves(renewed)}
	run_slot("user://phase6-migration-single.json",source,renewed,binding,next_binding,false)
	run_slot("user://phase6-migration-multi.json",source,renewed,binding,next_binding,true)
	print("PHASE6 MIGRATION: ",failures," failures")
	quit(0 if failures==0 else 1)
