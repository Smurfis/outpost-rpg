extends RefCounted
## Debug-only disposable-slot preview. Never a production acceptance flag.
## The original scoped owner chain remains the sole durable authority.
const REGIONAL=preload("res://scripts/world/island_regional_topology.gd")
const LEDGER=preload("res://scripts/world/island_ownership_ledger.gd")
const WATER=preload("res://scripts/world/island_native_water.gd")
const PERMIT_PATH:="user://outpost_cave_preview.allow"
const PERMIT_TEXT:="OUTPOST_DISPOSABLE_CAVE_PREVIEW_V1"

static func enabled()->bool:
	return OS.is_debug_build() and OS.get_environment("OUTPOST_DURABLE_CAVE_PREVIEW")=="1" and OS.get_environment("OUTPOST_MULTI_OWNER_STREAMING")=="1" and OS.get_environment("OUTPOST_NATIVE_CAVE_PRESENTATION")=="1" and FileAccess.file_exists(PERMIT_PATH) and FileAccess.get_file_as_string(PERMIT_PATH).strip_edges()==PERMIT_TEXT

## Used before world construction. Ordinary single owners retain their
## historical recovery path; every extended slot requires column streaming.
## Cave receipts additionally require the debug-only disposable permit.
static func boot_allowed(record:Dictionary)->bool:
	var decoded:=LEDGER.RESERVATIONS.decode(record)
	if not decoded.ok or decoded.areas.is_empty(): return false
	if decoded.areas.size()>1 and OS.get_environment("OUTPOST_MULTI_OWNER_STREAMING")!="1": return false
	return not LEDGER.RESERVATIONS.has_cave_receipts(record) or enabled()

static func record_ready(source,record:Dictionary,binding:Dictionary,mine:Dictionary)->bool:
	if not enabled() or mine.is_empty() or not REGIONAL.matches_record(source,record,binding): return false
	for receipt:Dictionary in record.get("receipts",[]):
		if receipt.version!=REGIONAL.CAVE_VERSION: continue
		var area:=Rect2i(int(receipt.area[0]),int(receipt.area[1]),48,48)
		if not REGIONAL.renewal_clear([area],mine) or not WATER.dry_cave_source(source,area,REGIONAL.APRON): return false
	return true

## An in-memory proposal must identify the exact new receipt, both
## predecessor/successor ledgers, and the actual original and worker
## sources. Not persisted or accepted as proof of runtime parity.
static func authorizes(previous:Dictionary,next:Dictionary,private_source,binding:Dictionary,authorization:Dictionary)->bool:
	if not enabled() or OS.get_environment("OUTPOST_MULTI_OWNER_ACQUIRE")!="1" or OS.get_environment("OUTPOST_CAVE_OWNER_CANDIDATE")!="1": return false
	if not LEDGER.transition_valid(previous,next) or previous.version!=LEDGER.REGIONAL_VERSION: return false
	if authorization.get("previous")!=LEDGER.digest(previous) or authorization.get("next")!=LEDGER.digest(next): return false
	var receipt:=REGIONAL.decode(authorization.get("receipt"))
	if receipt.is_empty() or receipt.version!=REGIONAL.CAVE_VERSION or receipt in previous.binding.receipts or receipt not in next.binding.receipts: return false
	var source:Variant=authorization.get("source")
	var mine:Variant=authorization.get("mine")
	if not mine is Dictionary or mine.is_empty(): return false
	var area:=Rect2i(int(receipt.area[0]),int(receipt.area[1]),48,48)
	var old_record:=LEDGER.to_record(previous)
	var new_record:=LEDGER.to_record(next)
	if not record_ready(source,new_record,binding,mine) or not record_ready(private_source,new_record,binding,mine): return false
	var fresh:=REGIONAL.propose_cave_add(source,private_source,old_record,binding,area,mine)
	return LEDGER.digest(fresh)==LEDGER.digest(next)
