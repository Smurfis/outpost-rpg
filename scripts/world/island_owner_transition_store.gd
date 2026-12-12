extends RefCounted
## Experimental Phase 4B durable transition adapter.
## CODEX REVIEW: now reached exclusively through ContinentalProgress for
## extended slots. Keep the original checkpoint authoritative; do not
## create a separate inventory or terrain authority. Runtime unverified.
## The first one-area intent/marker remains the immutable anchor. Subsequent
## append-only intents contain the same complete v6 checkpoint bytes.
const PROGRESS=preload("res://scripts/world/continental_progress.gd")
const LEDGER=preload("res://scripts/world/island_ownership_ledger.gd")
const REGIONAL=preload("res://scripts/world/island_regional_topology.gd")
const CAVE_ACTIVATION=preload("res://scripts/world/island_cave_activation.gd")

# Test-only synchronous observation seam. No environment or GM command
# installs it; only an isolated debug fixture explicitly assigns a
# Callable. Normal gameplay has no callback and no additional I/O.
static var acquisition_test_observer:Callable

static func _observe_acquisition(stage:String,path:String,checkpoint_bytes:String)->void:
	if OS.is_debug_build() and path=="user://recovery-v2-player.json" and acquisition_test_observer.is_valid():
		acquisition_test_observer.call(stage,path,checkpoint_bytes)

static func _intent(path:String,count:int)->String:
	return "%s.owner.add.%d.intent" % [path,count]

static func _marker(path:String,count:int)->String:
	return "%s.owner.add.%d.commit" % [path,count]

# Deliberately use the existing extension namespace: older runtimes
# fail closed on an unfamiliar non-numeric transition, even for one area.
static func _scope_intent(path:String)->String:
	return path+".owner.add.scope.intent"

static func _scope_marker(path:String)->String:
	return path+".owner.add.scope.commit"

# Separate scoped append namespace preserves all existing numeric legacy
# intent names. Older readers fail closed on unfamiliar suffixes.
static func _scoped_add_intent(path:String,count:int)->String:
	return "%s.owner.add.scope.%d.intent"%[path,count]

static func _scoped_add_marker(path:String,count:int)->String:
	return "%s.owner.add.scope.%d.commit"%[path,count]

static func _scope_envelope(previous:Dictionary,next:Dictionary,bytes:String)->Dictionary:
	if not LEDGER.migration_valid(previous,next): return {}
	var raw:Variant=JSON.parse_string(bytes)
	if not raw is Dictionary or raw.get("version")!=6 or not raw.get("inventory") is Dictionary or not raw.get("player_voxel_region_manifest") is Dictionary or raw.has("player_voxel_edits"): return {}
	if LEDGER.digest(LEDGER.from_record(raw.get("island_ownership")))!=LEDGER.digest(next): return {}
	return {"version":1,"kind":"regional_scope","previous":LEDGER.digest(previous),"next":LEDGER.digest(next),"checkpoint":bytes,"checkpoint_digest":bytes.sha256_text()}

## JSON numbers may deserialize as floats. Compare the exact allowed
## envelope schema and normalized version, not Variant dictionary identity.
## Never normalize the checkpoint string, receipt digests or marker bytes.
static func _same_envelope(raw:Variant,expected:Dictionary)->bool:
	if not raw is Dictionary or expected.is_empty() or raw.size()!=expected.size(): return false
	if not LEDGER.RESERVATIONS._integer(raw.get("version")) or int(raw.version)!=int(expected.version): return false
	for field:String in expected:
		if field=="version": continue
		if not raw.get(field) is String or raw[field]!=expected[field]: return false
	return true

static func has_extensions(path:String)->bool:
	return not PROGRESS.extension_files(path).is_empty()

## Scan and validate the complete contiguous chain before writing anything.
## A missing link, corrupt intent/marker, or second pending intent fails
## closed. A historical committed intent need not retain old edit pages.
static func inspect(path:String)->Dictionary:
	if not path.begins_with("user://") or not FileAccess.file_exists(path+".owner.commit"): return {}
	# Unknown/malformed durable sidecars must not be silently ignored.
	for suffix:String in PROGRESS.extension_files(path):
		if suffix in ["scope.intent","scope.commit"]: continue
		var parts:=suffix.split(".")
		if parts.size()==3 and parts[0]=="scope":
			if not parts[1].is_valid_int() or str(int(parts[1]))!=parts[1] or int(parts[1])<2 or int(parts[1])>LEDGER.RESERVATIONS.MAX_AREAS or parts[2] not in ["intent","commit"]: return {}
			continue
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
	var previous:Dictionary={}
	var scoped_intent:=FileAccess.file_exists(_scope_intent(path))
	var scoped_marker:=FileAccess.file_exists(_scope_marker(path))
	if scoped_intent or scoped_marker:
		if not pending.is_empty() or not scoped_intent: return {}
		var bytes:=FileAccess.get_file_as_string(_scope_intent(path))
		var envelope:Variant=JSON.parse_string(bytes)
		if not envelope is Dictionary or not envelope.get("checkpoint") is String: return {}
		var raw:Variant=JSON.parse_string(envelope.checkpoint)
		if not raw is Dictionary: return {}
		var next:=LEDGER.from_record(raw.get("island_ownership"))
		var verified:=_scope_envelope(ledger,next,envelope.checkpoint)
		if not _same_envelope(envelope,verified): return {}
		if scoped_marker:
			if FileAccess.get_file_as_string(_scope_marker(path))!=bytes.sha256_text(): return {}
		else:
			previous=ledger
			pending={"scope":true,"intent_hash":bytes.sha256_text(),"checkpoint":envelope.checkpoint}
		ledger=next
	# Scoped additions are possible only after the same-area migration
	# was marked. Validate every suffix against the actual starting count.
	var start_count:int=ledger.areas.size()
	var scoped_gap:=false
	for count:int in range(2,LEDGER.RESERVATIONS.MAX_AREAS+1):
		var intent_path:=_scoped_add_intent(path,count)
		var marker_path:=_scoped_add_marker(path,count)
		var has_intent:=FileAccess.file_exists(intent_path)
		var has_marker:=FileAccess.file_exists(marker_path)
		if count<=start_count:
			if has_intent or has_marker: return {}
			continue
		if not has_intent and not has_marker:
			scoped_gap=true
			continue
		if not scoped_marker or ledger.version!=LEDGER.REGIONAL_VERSION or scoped_gap or not pending.is_empty() or not has_intent: return {}
		var bytes:=FileAccess.get_file_as_string(intent_path)
		var envelope:Variant=JSON.parse_string(bytes)
		var transition:=LEDGER.validate_intent(envelope,ledger)
		if transition.is_empty() or transition.ledger.areas.size()!=count or not _same_envelope(envelope,LEDGER.make_intent(ledger,transition.ledger,envelope.checkpoint)): return {}
		if has_marker:
			if FileAccess.get_file_as_string(marker_path)!=bytes.sha256_text(): return {}
		else:
			previous=ledger
			pending={"scoped_add":true,"count":count,"intent_hash":bytes.sha256_text(),"checkpoint":envelope.checkpoint}
		ledger=transition.ledger
	return {"ledger":ledger,"pending":pending,"previous":previous}

## Replay only the newest unmarked intent. An already marked transition
## must NEVER overwrite a later ordinary gameplay checkpoint on restart.
static func recover(path:String)->Dictionary:
	var state:=inspect(path)
	if state.is_empty(): return {}
	# Check readable newer owner metadata BEFORE replay can overwrite it.
	if _conflicts_with_chain(path,state.ledger,state.previous) or _conflicts_with_chain(path+".bak",state.ledger,state.previous): return {}
	var pending:Dictionary=state.pending
	if pending.is_empty(): return state.ledger
	var payload:String=pending.checkpoint
	if pending.get("scope",false) or pending.get("scoped_add",false):
		# A lost marker must not replay over a newer scoped gameplay save.
		# Before the marker, the only possible scoped bytes are the intent.
		for destination:String in [path,path+".bak"]:
			if not FileAccess.file_exists(destination): continue
			var existing:=FileAccess.get_file_as_string(destination)
			var claimed:Variant=JSON.parse_string(existing)
			if claimed is Dictionary and LEDGER.digest(LEDGER.from_record(claimed.get("island_ownership")))==LEDGER.digest(state.ledger) and existing!=payload: return {}
	var raw:Variant=JSON.parse_string(payload)
	if not raw is Dictionary or PROGRESS._read_region_manifest(path+".regions",raw.get("player_voxel_region_manifest"),false).is_empty(): return {}
	for destination:String in [path+".bak",path]:
		if not PROGRESS._publish_bytes(destination,payload): return {}
		if pending.get("scoped_add",false):
			_observe_acquisition("backup" if destination==path+".bak" else "primary",path,payload)
	var marker_path:String
	if pending.get("scope",false): marker_path=_scope_marker(path)
	elif pending.get("scoped_add",false): marker_path=_scoped_add_marker(path,int(pending.count))
	else: marker_path=_marker(path,int(pending.count))
	if not PROGRESS._publish_bytes(marker_path,str(pending.intent_hash)): return {}
	if pending.get("scoped_add",false): _observe_acquisition("marker",path,payload)
	return state.ledger

static func _matches(raw:Dictionary,ledger:Dictionary)->bool:
	var expected:=LEDGER.digest(ledger)
	return not expected.is_empty() and raw.has("player_voxel_region_manifest") and LEDGER.digest(LEDGER.from_record(raw.get("island_ownership")))==expected

## A readable checkpoint can reveal a lost tail of the sidecar chain.
## Even if its immutable pages are damaged, never roll back a newer
## owner identity to an older matching backup.
static func _conflicts_with_chain(path:String,ledger:Dictionary,previous:Dictionary={})->bool:
	if not FileAccess.file_exists(path): return false
	var raw:Variant=JSON.parse_string(FileAccess.get_file_as_string(path))
	if not raw is Dictionary or not raw.has("island_ownership"): return false
	var claimed:=LEDGER.from_record(raw.island_ownership)
	if claimed.is_empty(): return true
	if not previous.is_empty() and LEDGER.digest(claimed)==LEDGER.digest(previous): return false
	if claimed.binding!=ledger.binding or claimed.version!=ledger.version: return true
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
static func acquire(path:String,previous:Variant,checkpoint_bytes:String,scope_source=null,scope_binding:Dictionary={},cave_authorization:Dictionary={})->Dictionary:
	var current:=recover(path)
	# A caller with a stale predecessor must reload, never roll back a
	# newer or ambiguous durable decision.
	if current.is_empty() or LEDGER.digest(current)!=LEDGER.digest(previous): return {"ok":false,"durable_pending":has_extensions(path)}
	if load_matching(path,false).is_empty(): return {"ok":false,"durable_pending":false}
	var raw:Variant=JSON.parse_string(checkpoint_bytes)
	if not raw is Dictionary: return {"ok":false,"durable_pending":false}
	var next:=LEDGER.from_record(raw.get("island_ownership"))
	if not LEDGER.transition_valid(current,next): return {"ok":false,"durable_pending":false}
	if current.version==LEDGER.REGIONAL_VERSION:
		if not REGIONAL.matches_record(scope_source,LEDGER.to_record(current),scope_binding) or not REGIONAL.matches_record(scope_source,LEDGER.to_record(next),scope_binding): return {"ok":false,"durable_pending":false}
		# Never treat a surface receipt as cave authority. Explicit debug
		# preview must re-prove the exact scoped addition from both sources.
		for receipt:Dictionary in next.binding.receipts:
			if receipt in current.binding.receipts: continue
			var area:=Rect2i(int(receipt.area[0]),int(receipt.area[1]),48,48)
			if receipt.version==REGIONAL.CAVE_VERSION:
				if not CAVE_ACTIVATION.authorizes(current,next,scope_source,scope_binding,cave_authorization): return {"ok":false,"durable_pending":false}
			elif receipt.version!=1 or not cave_authorization.is_empty() or REGIONAL.intersects_natural_cave(scope_source,area): return {"ok":false,"durable_pending":false}
	var envelope:=LEDGER.make_intent(current,next,checkpoint_bytes)
	if envelope.is_empty() or PROGRESS._read_region_manifest(path+".regions",raw.get("player_voxel_region_manifest"),false).is_empty():
		return {"ok":false,"durable_pending":false}
	var count:int=next.areas.size()
	var scoped:bool=current.version==LEDGER.REGIONAL_VERSION
	var target:=_scoped_add_intent(path,count) if scoped else _intent(path,count)
	var marker:=_scoped_add_marker(path,count) if scoped else _marker(path,count)
	if FileAccess.file_exists(target) or FileAccess.file_exists(marker): return {"ok":false,"durable_pending":true}
	if scoped: _observe_acquisition("before_intent",path,checkpoint_bytes)
	if not PROGRESS._publish_bytes(target,JSON.stringify(envelope)):
		return {"ok":false,"durable_pending":FileAccess.file_exists(target)}
	if scoped: _observe_acquisition("intent",path,checkpoint_bytes)
	var recovered:=recover(path)
	if recovered.is_empty() or LEDGER.digest(recovered)!=LEDGER.digest(next): return {"ok":false,"durable_pending":true}
	return {"ok":true,"durable_pending":false,"ledger":recovered}

## Migration copies the latest *readable matching* checkpoint on disk,
## changing only island_ownership. No caller-provided inventory, resume
## or page manifest can enter this transaction. Caller runs at boot,
## before worker/actor admission, with the hydrated live source.
static func migrate_scope(path:String,expected:Dictionary,source,binding:Dictionary)->Dictionary:
	if not path.begins_with("user://") or not FileAccess.file_exists(path+".owner.commit") or FileAccess.file_exists(_scope_intent(path)) or FileAccess.file_exists(_scope_marker(path)): return {}
	var current:=recover(path)
	if current.is_empty() or current.version!=LEDGER.VERSION or LEDGER.digest(current)!=LEDGER.digest(LEDGER.from_record(expected)):
		push_warning("Regional migration rejected: predecessor chain mismatch")
		return {}
	var next_record:=REGIONAL.migrate_record(source,expected,binding)
	var next:=LEDGER.from_record(next_record)
	if not LEDGER.migration_valid(current,next):
		push_warning("Regional migration rejected: source proof or migration identity mismatch")
		return {}
	var raw:Variant=null
	for candidate:String in [path,path+".bak"]:
		if not _matches(PROGRESS._read(candidate,path+".regions",false),current): continue
		raw=JSON.parse_string(FileAccess.get_file_as_string(candidate))
		if raw is Dictionary and raw.get("version")==6 and not raw.has("player_voxel_edits"): break
		raw=null
	if not raw is Dictionary or not _matches(raw,current):
		push_warning("Regional migration rejected: no matching current v6 checkpoint")
		return {}
	if PROGRESS._read_region_manifest(path+".regions",raw.get("player_voxel_region_manifest"),false).is_empty():
		push_warning("Regional migration rejected: invalid edit page manifest")
		return {}
	raw["island_ownership"]=LEDGER.to_record(next)
	var bytes:=JSON.stringify(raw)
	var envelope:=_scope_envelope(current,next,bytes)
	if envelope.is_empty():
		push_warning("Regional migration rejected: invalid intent payload")
		return {}
	# The intent rename is the point of no return. An ambiguous failure
	# requires restart/recovery; never delete an intent to resume old saves.
	if not PROGRESS._publish_bytes(_scope_intent(path),JSON.stringify(envelope)): return {}
	var recovered:=recover(path)
	if LEDGER.digest(recovered)!=LEDGER.digest(next):
		push_warning("Regional migration pending: durable intent requires recovery")
		return {}
	return LEDGER.to_record(recovered)
