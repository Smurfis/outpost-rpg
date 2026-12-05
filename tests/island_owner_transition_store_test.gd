extends SceneTree
const LEDGER=preload("res://scripts/world/island_ownership_ledger.gd")
const TRANSITIONS=preload("res://scripts/world/island_owner_transition_store.gd")
const PROGRESS=preload("res://scripts/world/continental_progress.gd")
const RES=LEDGER.RESERVATIONS
const STORE=preload("res://scripts/world/voxel_section_store.gd")
var failures:=0

func check(ok:bool,message:String)->void:
	if not ok:
		failures+=1
		push_error("OWNER TRANSITION: "+message)

static func first_record()->Dictionary:
	var id:="fractal_physical_goblin_mine_1_64012"
	return {"version":2,"surface_trial":1,"world_seed":64012,"site_id":id,"cycle":0,"layout_seed":RES.REGISTRY.cycle_seed(64012,id,0,"initial"),"generator_version":RES.REGISTRY.GENERATOR_VERSION,"topology_digest":RES.topology_digest({"floors":{},"ceilings":{}}),"roads_digest":RES.roads_digest({}),"areas":[[288,-192]]}

func _initialize()->void:
	# Unique isolated fixture directory; never inspect a real player slot.
	var path:="user://phase4b-owner-test-%d-%d/progress.json" % [OS.get_process_id(),Time.get_ticks_usec()]
	var first:=LEDGER.from_record(first_record())
	var second:=LEDGER.propose_add(first,Rect2i(336,-192,48,48))
	var third:=LEDGER.propose_add(second,Rect2i(240,-192,48,48))
	var voxels:=STORE.new()
	voxels.set_generated_uniform(Vector3i(20,0,-12),3)
	voxels.set_edit(Vector3i(335,5,-180),0)
	var initial:Dictionary={"version":5,"inventory":{"stone":4},"player_voxel_edits":voxels.serialise_edits(),"island_ownership":LEDGER.to_record(first),"construction_tool_condition":{"pickaxe":99}}
	if not PROGRESS.save_progress(path,initial,true,true):
		check(false,"Existing one-area acquisition failed")
		quit(1); return
	var original:=FileAccess.get_file_as_string(path)
	var baseline:Variant=JSON.parse_string(original)
	if not baseline is Dictionary:
		check(false,"Missing baseline checkpoint")
		quit(1); return
	var original_intent:=FileAccess.get_file_as_string(path+".owner.intent")
	var original_marker:=FileAccess.get_file_as_string(path+".owner.commit")
	check(LEDGER.digest(TRANSITIONS.recover(path))==LEDGER.digest(first),"Legacy committed anchor not recognized")

	# Simulate a newly acquired neighbour and its separate edit page. The
	# intent alone must not authorize movement; it only commits save identity.
	voxels.set_generated_uniform(Vector3i(21,0,-12),3)
	voxels.set_edit(Vector3i(336,5,-180),0)
	var next:Dictionary=baseline.duplicate(true)
	next.island_ownership=LEDGER.to_record(second)
	next.inventory.stone=5
	next.construction_tool_condition.pickaxe=98
	next.player_voxel_region_manifest=PROGRESS._write_region_manifest(path+".regions",voxels.serialise_edits())
	var next_bytes:=JSON.stringify(next)
	var invalid:=next.duplicate(true)
	invalid.player_voxel_region_manifest={"version":"1","pages":[["1","-1","0".repeat(64)]]}
	check(not TRANSITIONS.acquire(path,first,JSON.stringify(invalid)).ok and not TRANSITIONS.has_extensions(path),"Invalid page allowed durable acquisition")
	var envelope:=LEDGER.make_intent(first,second,next_bytes)
	check(not envelope.is_empty(),"Second transition could not be prepared")
	if envelope.is_empty(): quit(1); return

	# CODEX REVIEW: deterministic simulated termination boundaries; run a
	# separate process kill/restart matrix after wiring the live save adapter.
	# First interruption: intent published, main/backup still old.
	var intent_bytes:=JSON.stringify(envelope)
	check(PROGRESS._publish_bytes(TRANSITIONS._intent(path,2),intent_bytes),"Could not inject pending intent")
	check(FileAccess.get_file_as_string(path)==original,"Intent unexpectedly mutated current checkpoint")
	var pending:=TRANSITIONS.inspect(path)
	check(not pending.is_empty() and not pending.get("pending",{}).is_empty(),"Pending intent was not recognized")
	var loaded:=PROGRESS.load_progress(path)
	check(loaded.get("inventory",{}).get("stone")==5 and loaded.get("construction_tool_condition",{}).get("pickaxe")==98,"Replay mixed inventory or condition revisions")
	check(loaded.get("player_voxel_edits",[])==voxels.serialise_edits(),"Replay lost native seam edits")
	check(FileAccess.get_file_as_string(path+".bak")==next_bytes and FileAccess.get_file_as_string(path)==next_bytes,"Replay did not replace both checkpoint files")
	check(FileAccess.get_file_as_string(TRANSITIONS._marker(path,2))==intent_bytes.sha256_text(),"Replay failed to bind commit marker")

	# Committed owner survives ordinary later progress; do not replay old
	# acquisition bytes or accept an old-owner backup on corruption.
	var later:=next.duplicate(true)
	later.inventory.stone=9
	check(PROGRESS.save_progress(path,later,true),"Ordinary later checkpoint through public API failed")
	check(TRANSITIONS.load_matching(path).get("inventory",{}).get("stone")==9,"Committed intent rewound later progress")
	check(not PROGRESS.save_progress(path,baseline,true),"Ordinary save downgraded committed ownership")
	check(FileAccess.get_file_as_string(path+".bak")==next_bytes,"Ordinary save did not retain prior exact checkpoint")
	check(PROGRESS._publish_bytes(path+".bak",original) and PROGRESS._publish_bytes(path,"corrupt"),"Could not inject mismatched fallback")
	check(PROGRESS.load_progress(path).is_empty(),"Fallback silently removed committed ownership")
	check(PROGRESS._publish_bytes(path,JSON.stringify(later)) and PROGRESS._publish_bytes(path+".bak",next_bytes),"Could not restore matching checkpoints")

	# Second acquisition through the actual adapter, not just a staged file.
	var final:=later.duplicate(true)
	final.island_ownership=LEDGER.to_record(third)
	final.inventory.stone=10
	var final_bytes:=JSON.stringify(final)
	OS.set_environment("OUTPOST_MULTI_OWNER_ACQUIRE","0")
	check(not PROGRESS.save_progress(path,final,true,true),"Ungated acquisition succeeded")
	check(not PROGRESS.save_progress(path,final,true,false),"Ordinary save acquired a region")
	OS.set_environment("OUTPOST_MULTI_OWNER_ACQUIRE","1")
	check(PROGRESS.save_progress(path,final,true,true),"Third owner acquisition through public API failed")
	OS.unset_environment("OUTPOST_MULTI_OWNER_ACQUIRE")
	check(LEDGER.digest(TRANSITIONS.recover(path))==LEDGER.digest(third),"Third owner digest mismatch")
	check(TRANSITIONS.load_matching(path).get("inventory",{}).get("stone")==10,"Third owner progress not readable")
	check(FileAccess.get_file_as_string(path+".owner.intent")==original_intent and FileAccess.get_file_as_string(path+".owner.commit")==original_marker,"Original owner anchor was overwritten")
	check(not TRANSITIONS.acquire(path,second,final_bytes).ok,"Stale writer repeated acquisition")
	# Simulate a crash after main/backup publication but before marker.
	var marker:=TRANSITIONS._marker(path,3)
	check(DirAccess.remove_absolute(ProjectSettings.globalize_path(marker))==OK,"Could not simulate unmarked publication")
	check(LEDGER.digest(TRANSITIONS.recover(path))==LEDGER.digest(third) and FileAccess.file_exists(marker),"Unmarked publication did not recover")
	# Corrupt marker, missing link, and orphan later marker must fail closed.
	var marker_bytes:=FileAccess.get_file_as_string(marker)
	check(PROGRESS._publish_bytes(marker,"corrupt"),"Could not corrupt marker")
	check(TRANSITIONS.load_matching(path).is_empty(),"Corrupt marker accepted")
	check(PROGRESS._publish_bytes(marker,marker_bytes),"Could not restore marker")
	var second_intent:=TRANSITIONS._intent(path,2)
	check(DirAccess.remove_absolute(ProjectSettings.globalize_path(second_intent))==OK,"Could not simulate missing predecessor")
	check(TRANSITIONS.load_matching(path).is_empty(),"Broken ownership chain accepted")
	check(PROGRESS._publish_bytes(second_intent,intent_bytes),"Could not restore predecessor")
	check(PROGRESS._publish_bytes(TRANSITIONS._marker(path,5),"orphan"),"Could not simulate orphan marker")
	check(PROGRESS.load_progress(path).is_empty(),"Orphan later marker accepted")
	check(DirAccess.remove_absolute(ProjectSettings.globalize_path(TRANSITIONS._marker(path,5)))==OK,"Could not remove fixture orphan")
	check(PROGRESS._publish_bytes(path+".owner.add.999.commit","unknown"),"Could not inject out-of-range sidecar")
	check(PROGRESS.load_progress(path).is_empty(),"Unknown owner sidecar ignored")
	check(DirAccess.remove_absolute(ProjectSettings.globalize_path(path+".owner.add.999.commit"))==OK,"Could not remove unknown sidecar")
	# Simulate loss of every extension sidecar while newer raw checkpoints
	# remain readable. The one-area anchor must not permit a rollback.
	for count:int in [2,3]:
		for sidecar:String in [TRANSITIONS._intent(path,count),TRANSITIONS._marker(path,count)]:
			check(DirAccess.remove_absolute(ProjectSettings.globalize_path(sidecar))==OK,"Could not remove extension sidecar")
	check(PROGRESS.load_progress(path).is_empty(),"Lost extension chain silently selected first owner")
	check(not PROGRESS.save_progress(path,baseline,true),"Lost extension chain allowed old-owner save")
	print("OWNER TRANSITION STORE: ",failures," failures; isolated evidence ",path)
	quit(0 if failures==0 else 1)
