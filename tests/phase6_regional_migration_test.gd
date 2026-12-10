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
	var proposed:=PROOF.migrate_record(source,record,binding)
	check(LEDGER.migration_valid(old_ledger,LEDGER.from_record(proposed)),"source migration proposal invalid before disk publication")
	OS.set_environment("OUTPOST_REGIONAL_OWNER_MIGRATION","0")
	check(PROGRESS.migrate_regional_owner(path,record,source,binding).is_empty(),"flag-off migration accepted")
	OS.set_environment("OUTPOST_REGIONAL_OWNER_MIGRATION","1")
	check(PROGRESS.migrate_regional_owner(path,record,renewed,renewed_binding).is_empty(),"mismatched legacy source migrated")
	check(not FileAccess.file_exists(TRANS._scope_intent(path)),"failed migration published intent")
	var scoped:=PROGRESS.migrate_regional_owner(path,record,source,binding)
	if scoped.is_empty():
		check(false,"durable scope migration failed; intent=%s marker=%s inspected=%s"%[str(FileAccess.file_exists(TRANS._scope_intent(path))),str(FileAccess.file_exists(TRANS._scope_marker(path))),str(not TRANS.inspect(path).is_empty())])
		return
	var new_ledger:=LEDGER.from_record(scoped)
	var new_bytes:=FileAccess.get_file_as_string(path)
	var new_raw:=read_raw(path)
	var envelope:=TRANS._scope_envelope(old_ledger,new_ledger,new_bytes)
	var decoded_envelope:Dictionary=JSON.parse_string(JSON.stringify(envelope))
	check(TRANS._same_envelope(decoded_envelope,envelope),"scope envelope rejected JSON roundtrip")
	decoded_envelope.version=1.5
	check(not TRANS._same_envelope(decoded_envelope,envelope),"fractional version accepted")
	decoded_envelope.version=1.0
	decoded_envelope["extra"]=true
	check(not TRANS._same_envelope(decoded_envelope,envelope),"unknown scope field accepted")
	decoded_envelope.erase("extra")
	decoded_envelope.checkpoint_digest="0".repeat(64)
	check(not TRANS._same_envelope(decoded_envelope,envelope),"changed checkpoint hash accepted")
	check(LEDGER.migration_valid(old_ledger,new_ledger),"migration changed owner set")
	check(same_progress(old_raw,new_raw),"migration changed non-owner checkpoint fields")
	check(PROOF.matches_record(renewed,scoped,renewed_binding),"independent renewed source rejected")
	check(not PROOF.matches_record(renewed,record,renewed_binding),"legacy global guard weakened")
	check(LEDGER.propose_add(new_ledger,Rect2i(192,-192,48,48)).is_empty(),"legacy append without scoped proof admitted")
	check(PROGRESS.migrate_regional_owner(path,record,source,binding).is_empty(),"second migration accepted")
	# Simulate interruption after only backup was published. No marker
	# means the immutable intent must finish the exact same transaction.
	var marker:=TRANS._scope_marker(path)
	var marker_bytes:=FileAccess.get_file_as_string(marker)
	check(DirAccess.remove_absolute(ProjectSettings.globalize_path(marker))==OK,"fixture could not remove marker")
	check(PROGRESS._publish_bytes(path,old_bytes),"fixture could not restore predecessor main")
	check(LEDGER.digest(LEDGER.from_record(PROGRESS.load_progress(path,false).get("island_ownership")))==LEDGER.digest(new_ledger),"pending migration did not recover")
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
	# Extend the actual migrated checkpoint after an unrelated mine
	# cycle. The immutable original scoped proofs must not change.
	var base_count:int=new_ledger.areas.size()
	var before_add:=FileAccess.get_file_as_string(path)
	var area:=Rect2i(288-base_count*48,-192,48,48)
	var addition:=PROOF.propose_scoped_add(renewed,renewed,scoped,renewed_binding,area)
	if addition.is_empty():
		check(false,"source-backed scoped addition failed")
		return
	var next_record:=LEDGER.to_record(addition)
	check(LEDGER.transition_valid(new_ledger,addition),"scoped monotonic transition rejected")
	var tampered:=next_record.duplicate(true)
	for receipt:Dictionary in tampered.receipts:
		if receipt.area!=[area.position.x,area.position.y]:
			receipt.digest="0".repeat(64)
			break
	check(not LEDGER.transition_valid(new_ledger,LEDGER.from_record(tampered)),"existing proof replacement admitted")
	var expanded:=PROGRESS.load_progress(path,true)
	expanded.island_ownership=next_record
	expanded.inventory.stone=23
	check(not PROGRESS.save_progress(path,expanded,true,true),"proof-free disk append admitted")
	var forged:=expanded.duplicate(true)
	for receipt:Dictionary in forged.island_ownership.receipts:
		if receipt.area==[area.position.x,area.position.y]: receipt.digest="0".repeat(64)
	check(not PROGRESS.save_progress(path,forged,true,true,renewed,renewed_binding),"invented new proof admitted")
	if not PROGRESS.save_progress(path,expanded,true,true,renewed,renewed_binding):
		check(false,"durable scoped append failed")
		return
	var add_bytes:=FileAccess.get_file_as_string(path)
	var add_marker:=TRANS._scoped_add_marker(path,base_count+1)
	var add_hash:=FileAccess.get_file_as_string(add_marker)
	check(not add_hash.is_empty(),"scoped append marker missing")
	check(LEDGER.digest(TRANS.recover(path))==LEDGER.digest(addition),"scoped chain recovery failed")
	check(DirAccess.remove_absolute(ProjectSettings.globalize_path(add_marker))==OK,"fixture append interruption failed")
	check(PROGRESS._publish_bytes(path,before_add),"fixture predecessor main restore failed")
	check(LEDGER.digest(LEDGER.from_record(PROGRESS.load_progress(path,false).get("island_ownership")))==LEDGER.digest(addition),"interrupted scoped append not recovered")
	check(FileAccess.get_file_as_string(path)==add_bytes and FileAccess.get_file_as_string(path+".bak")==add_bytes,"scoped replay bytes differ")
	check(FileAccess.get_file_as_string(add_marker)==add_hash,"scoped replay marker differs")
	var advance:=PROGRESS.load_progress(path,true)
	check(advance.get("player_voxel_edits",[])==[[18,0,-12,17,3]],"scoped append lost edit page")
	advance.inventory.stone=29
	check(PROGRESS.save_progress(path,advance,true),"post-append ordinary checkpoint rejected")
	check(int(PROGRESS.load_progress(path,false).get("inventory",{}).get("stone",-1))==29,"marked scoped append replayed stale inventory")
	check(DirAccess.remove_absolute(ProjectSettings.globalize_path(add_marker))==OK,"fixture lost append marker failed")
	var newest:=FileAccess.get_file_as_string(path)
	check(PROGRESS.load_progress(path,false).is_empty(),"lost scoped append marker accepted newer progress")
	check(FileAccess.get_file_as_string(path)==newest,"lost append marker rolled back progress")
	check(PROGRESS._publish_bytes(add_marker,add_hash),"append marker restoration failed")
	# A second append must extend the first, not replay migration.
	var second_area:=Rect2i(area.position.x-48,area.position.y,48,48)
	var second:=PROOF.propose_scoped_add(renewed,renewed,next_record,renewed_binding,second_area)
	if second.is_empty():
		check(false,"second scoped addition proof failed")
		return
	advance.island_ownership=LEDGER.to_record(second)
	check(PROGRESS.save_progress(path,advance,true,true,renewed,renewed_binding),"second scoped append failed")
	check(LEDGER.digest(TRANS.recover(path))==LEDGER.digest(second),"second scoped append chain mismatch")
	var first_intent:=TRANS._scoped_add_intent(path,base_count+1)
	var first_bytes:=FileAccess.get_file_as_string(first_intent)
	check(DirAccess.remove_absolute(ProjectSettings.globalize_path(first_intent))==OK,"fixture missing chain link failed")
	check(PROGRESS.load_progress(path,false).is_empty(),"missing historical scoped append accepted")
	check(PROGRESS._publish_bytes(first_intent,first_bytes),"fixture restore chain failed")
	check(LEDGER.digest(TRANS.recover(path))==LEDGER.digest(second),"restored scoped append chain rejected")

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
