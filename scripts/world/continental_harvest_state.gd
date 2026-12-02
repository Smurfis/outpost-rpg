extends RefCounted
## Sparse mainland harvest state stored in the same player checkpoint as
## inventory and XP. Runtime cooldowns use monotonic time; the save records
## remaining milliseconds and a wall-clock checkpoint for offline regrowth.
const LIMIT := 2048
const MAX_COOLDOWN_MS := 28000
const SCHEMA := 1

static func valid_id(id: Variant, extent:int=1024) -> bool:
	if not id is String or id.length()>32: return false
	var parts: PackedStringArray = (id as String).split(":")
	if parts.size()!=3 or parts[0]!="natural": return false
	for i in [1,2]:
		if not parts[i].is_valid_int() or str(int(parts[i]))!=parts[i]: return false
		var coordinate := int(parts[i])
		if coordinate < -extent or coordinate >= extent or posmod(coordinate,4)!=2: return false
	return int(parts[1]) < -96 or int(parts[1]) >= 96 or int(parts[2]) < -96 or int(parts[2]) >= 96

static func integer(value: Variant,low: int,high: int) -> bool:
	return (value is int or value is float) and is_finite(float(value)) and float(value)>=low and float(value)<=high and float(value)==floorf(float(value))

static func pack(history: Dictionary,seed_value: int,profile: String,now_ticks: int,now_unix_ms: int, extent:int=1024, extended:bool=false) -> Dictionary:
	var records: Dictionary = {}
	for id in history:
		if not valid_id(id,extent): continue
		var state: Dictionary = history[id]
		if bool(state.active):
			records[id] = {"hits":int(state.hits),"remaining_ms":0}
		else:
			var remaining := clampi(int(state.until)-now_ticks,0,150000 if extended else MAX_COOLDOWN_MS)
			if remaining>0: records[id] = {"hits":0,"remaining_ms":remaining}
		while records.size()>LIMIT: records.erase(records.keys()[0])
	return {"schema":SCHEMA,"seed":str(seed_value),"profile":profile,"saved_at_ms":str(now_unix_ms),"records":records}

static func unpack(raw: Variant,seed_value: int,profile: String,now_ticks: int,now_unix_ms: int, extent:int=1024, extended:bool=false) -> Dictionary:
	if not raw is Dictionary or raw.get("schema")!=SCHEMA or raw.get("seed")!=str(seed_value) or raw.get("profile")!=profile: return {"ok":false}
	var saved_at: Variant = raw.get("saved_at_ms")
	if not saved_at is String or saved_at.length()>16 or not saved_at.is_valid_int() or int(saved_at)<0: return {"ok":false}
	var records: Variant = raw.get("records")
	if not records is Dictionary or records.size()>LIMIT: return {"ok":false}
	var elapsed := maxi(0,now_unix_ms-int(saved_at))
	var decoded: Dictionary = {}
	for id in records:
		var state: Variant = records[id]
		if not valid_id(id,extent) or not state is Dictionary or not integer(state.get("hits"),0,2) or not integer(state.get("remaining_ms"),0,150000 if extended else MAX_COOLDOWN_MS): return {"ok":false}
		var hits := int(state.hits)
		var remaining := int(state.remaining_ms)
		if (hits==0 and remaining==0) or (hits>0 and remaining!=0): return {"ok":false}
		if hits>0: decoded[id] = {"hits":hits,"active":true,"until":now_ticks}
		elif remaining>elapsed: decoded[id] = {"hits":0,"active":false,"until":now_ticks+remaining-elapsed}
	return {"ok":true,"history":decoded}
