extends RefCounted
## Experimental Phase 4B durable transition adapter.
## CODEX REVIEW: now reached exclusively through ContinentalProgress for
## extended slots. Keep the original checkpoint authoritative; do not
## create a separate inventory or terrain authority. Runtime unverified.
## The first one-area intent/marker remains the immutable anchor. Subsequent
## append-only intents contain the same complete v6 checkpoint bytes.
const PROGRESS=preload("res://scripts/world/continental_progress.gd")
const LEDGER=preload("res://scripts/world/island_ownership_ledger.gd")

static func _intent(path:String,count:int)->String:
	return "%s.owner.add.%d.intent" % [path,count]

static func _marker(path:String,count:int)->String:
	return "%s.owner.add.%d.commit" % [path,count]

static func has_extensions(path:String)->bool:
	return not PROGRESS.extension_files(path).is_empty()

## Scan and validate the complete contiguous chain before writing anything.
## A missing link, corrupt intent/marker, or second pending intent fails
## closed. A historical committed intent need not retain old edit pages.
static func inspect(path:String)->Dictionary:
	if not path.begins_with("user://") or not FileAccess.file_exists(path+".owner.commit"): return {}
	# Unknown/malformed durable sidecars must not be silently ignored.
	for suffix:String in PROGRESS.extension_files(path):
		var parts:=suffix.split(".")
		if parts.size()!=2 or not parts[0].is_valid_int(): return {}
		var count:int=int(parts[0])
		if str(count)!=parts[0] or count<2 or count>LEDGER.RESERVATIONS.MAX_AREAS or parts[1] not in ["intent","commit"]: return {}
	var ledger:=LEDGER.from_record(PROGRESS._recover_owner(path))
	if ledger.is_empty() or ledger.areas.size()!=1: return {}
	var pending:Dictionary={}
	var gap:=false
	for count in range(2,LEDGER.RESERVATIONS.MAX_AREAS+1):
		var intent_path:=_intent(path,count)
		var marker_path:=_marker(path,count)
		var has_intent:=FileAccess.file_exists(intent_path)
		var has_marker:=FileAccess.file_exists(marker_path)
		if not has_intent and not has_marker:
			gap=true
			continue
		if gap or not pending.is_empty() or not has_intent: return {}
		var bytes:=FileAccess.get_file_as_string(intent_path)
		var envelope:Variant=JSON.parse_string(bytes)
		var transition:=LEDGER.validate_intent(envelope,ledger)
		if transition.is_empty() or transition.ledger.areas.size()!=count: return {}
		if has_marker:
			if FileAccess.get_file_as_string(marker_path)!=bytes.sha256_text(): return {}
		else:
			# Do not interpret an uncommitted intent as a rollback permission.
			pending={"count":count,"intent_hash":bytes.sha256_text(),"checkpoint":envelope.checkpoint}
		ledger=transition.ledger
	return {"ledger":ledger,"pending":pending}

## Replay only the newest unmarked intent. An already marked transition
## must NEVER overwrite a later ordinary gameplay checkpoint on restart.
static func recover(path:String)->Dictionary:
	var state:=inspect(path)
	if state.is_empty(): return {}
	# Check readable newer owner metadata BEFORE replay can overwrite it.
	if _conflicts_with_chain(path,state.ledger) or _conflicts_with_chain(path+".bak",state.ledger): return {}
	var pending:Dictionary=state.pending
	if pending.is_empty(): return state.ledger
	var payload:String=pending.checkpoint
	var raw:Variant=JSON.parse_string(payload)
	if not raw is Dictionary or PROGRESS._read_region_manifest(path+".regions",raw.get("player_voxel_region_manifest"),false).is_empty(): return {}
	for destination:String in [path+".bak",path]:
		if not PROGRESS._publish_bytes(destination,payload): return {}
	if not PROGRESS._publish_bytes(_marker(path,int(pending.count)),str(pending.intent_hash)): return {}
	return state.ledger

static func _matches(raw:Dictionary,ledger:Dictionary)->bool:
	var expected:=LEDGER.digest(ledger)
	return not expected.is_empty() and raw.has("player_voxel_region_manifest") and LEDGER.digest(LEDGER.from_record(raw.get("island_ownership")))==expected

## A readable checkpoint can reveal a lost tail of the sidecar chain.
## Even if its immutable pages are damaged, never roll back a newer
## owner identity to an older matching backup.
static func _conflicts_with_chain(path:String,ledger:Dictionary)->bool:
	if not FileAccess.file_exists(path): return false
	var raw:Variant=JSON.parse_string(FileAccess.get_file_as_string(path))
	if not raw is Dictionary or not raw.has("island_ownership"): return false
	var claimed:=LEDGER.from_record(raw.island_ownership)
	if claimed.is_empty() or claimed.binding!=ledger.binding: return true
	for area:Array in claimed.areas:
		if area not in ledger.areas: return true
	return false

## Once an addition is durable, a checkpoint from a smaller ownership set
## is no longer an admissible fallback even if the file itself parses.
static func load_matching(path:String,expand:bool=true)->Dictionary:
	var ledger:=recover(path)
	if ledger.is_empty() or _conflicts_with_chain(path,ledger) or _conflicts_with_chain(path+".bak",ledger): return {}
	var main:=PROGRESS._read(path,path+".regions",expand)
	if _matches(main,ledger): return main
	var backup:=PROGRESS._read(path+".bak",path+".regions",expand)
	if _matches(backup,ledger): return backup
	return {}

## Ordinary saves advance the same main/backup checkpoint after an
## acquisition. Only the latest committed ownership set is admissible.
## CODEX REVIEW: regional payload creation now belongs to the public
## checkpoint entry point. Keep this private transaction-specific writer
## exclusive; no independent callers from live gameplay.
static func save_matching(path:String,checkpoint_bytes:String)->bool:
	if not has_extensions(path): return false
	var ledger:=recover(path)
	if ledger.is_empty() or _conflicts_with_chain(path,ledger) or _conflicts_with_chain(path+".bak",ledger): return false
	var raw:Variant=JSON.parse_string(checkpoint_bytes)
	if not raw is Dictionary or raw.get("version")!=6 or not raw.get("inventory") is Dictionary or raw.has("player_voxel_edits"): return false
	if not _matches(raw,ledger) or PROGRESS._read_region_manifest(path+".regions",raw.get("player_voxel_region_manifest"),false).is_empty(): return false
	var main:=PROGRESS._read(path,path+".regions",false)
	var backup:=PROGRESS._read(path+".bak",path+".regions",false)
	if not _matches(main,ledger) and not _matches(backup,ledger): return false
	if _matches(main,ledger):
		# Preserve exact old bytes, never an older ownership generation.
		if not PROGRESS._publish_bytes(path+".bak",FileAccess.get_file_as_string(path)): return false
	return PROGRESS._publish_bytes(path,checkpoint_bytes)

## Caller supplies the complete *current* checkpoint snapshot, not a
## stale copy of the original intent. All referenced pages must already
## be immutable and valid. This is the point of no return, before live
## publication. On an ambiguous failure, keep barriers installed.
static func acquire(path:String,previous:Variant,checkpoint_bytes:String)->Dictionary:
	var current:=recover(path)
	# A caller with a stale predecessor must reload, never roll back a
	# newer or ambiguous durable decision.
	if current.is_empty() or LEDGER.digest(current)!=LEDGER.digest(previous): return {"ok":false,"durable_pending":has_extensions(path)}
	if load_matching(path,false).is_empty(): return {"ok":false,"durable_pending":false}
	var raw:Variant=JSON.parse_string(checkpoint_bytes)
	if not raw is Dictionary: return {"ok":false,"durable_pending":false}
	var next:=LEDGER.from_record(raw.get("island_ownership"))
	var envelope:=LEDGER.make_intent(current,next,checkpoint_bytes)
	if envelope.is_empty() or PROGRESS._read_region_manifest(path+".regions",raw.get("player_voxel_region_manifest"),false).is_empty():
		return {"ok":false,"durable_pending":false}
	var count:int=next.areas.size()
	var target:=_intent(path,count)
	if FileAccess.file_exists(target) or FileAccess.file_exists(_marker(path,count)): return {"ok":false,"durable_pending":true}
	if not PROGRESS._publish_bytes(target,JSON.stringify(envelope)):
		return {"ok":false,"durable_pending":FileAccess.file_exists(target)}
	var recovered:=recover(path)
	if recovered.is_empty() or LEDGER.digest(recovered)!=LEDGER.digest(next): return {"ok":false,"durable_pending":true}
	return {"ok":true,"durable_pending":false,"ledger":recovered}
