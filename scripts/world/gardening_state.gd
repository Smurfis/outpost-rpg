extends RefCounted
## Deterministic gardening state. No second save file, inventory authority,
## terrain generator or live collider. All mutation plans are receipts for
## the existing RPG checkpoint/terrain publication coordinator.
const STORE=preload("res://scripts/world/voxel_section_store.gd")
const CARRY=preload("res://scripts/inventory/carry_capacity.gd")
const VERSION:=1
const MAX_PLOTS:=4096
const MAX_DRAG:=16
const MAX_SECTIONS:=4
const MAX_CLOCK:=2147483000
const MOIST_SECONDS:=180
const HEIGHT:=0.9
const DIRS:Array[Vector3i]=[Vector3i.FORWARD,Vector3i.RIGHT,Vector3i.BACK,Vector3i.LEFT]
# CODEX REVIEW: provisional active-world seconds; tune on actual gameplay.
# No offline clock, no random per-frame growth and no loaded-scene dependence.
const CROPS:Dictionary={
	"berry_seeds":{"crop":"berry","seconds":120,"yield":"berries","count":3},
	"herb_seeds":{"crop":"herb","seconds":90,"yield":"herbs","count":2},
	"oak_sapling":{"crop":"oak","seconds":180,"yield":"","count":0}
}
var clock:int=0
var revision:int=0
# Full-height grass rows retain an explicit override of lowered original
# paths. Natural untouched cells have no gardening row.
var rows:Dictionary={}

static func valid_cell(cell:Variant)->bool:
	return cell is Vector3i and absi(cell.x)<65536 and absi(cell.z)<65536 and absi(cell.y)<=128

static func _integer(value:Variant,low:int,high:int)->bool:
	return typeof(value) in [TYPE_INT,TYPE_FLOAT] and is_finite(float(value)) and value>=low and value<=high and int(value)==value

static func _blank(kind:String,at:int)->Dictionary:
	return {"kind":kind,"crop":"","growth":0,"updated":at,"moist_until":0}

static func crop_info(crop:String)->Dictionary:
	for row:Dictionary in CROPS.values():
		if row.crop==crop: return row
	return {}

func advance(seconds:int)->bool:
	if seconds<0 or seconds>3600 or clock+seconds>MAX_CLOCK: return false
	clock+=seconds
	return true

# Lazy settlement means an unloaded plot has exactly the same progress
# as a loaded one. Only time within its stored moist interval grows it.
func settled(row:Dictionary)->Dictionary:
	var next:=row.duplicate(true)
	if next.kind=="soil" and not str(next.crop).is_empty():
		var info:=crop_info(next.crop)
		var moist_elapsed:=maxi(0,mini(clock,int(next.moist_until))-int(next.updated))
		next.growth=mini(int(info.seconds),int(next.growth)+moist_elapsed)
	next.updated=clock
	return next

func surface(cell:Vector3i,fallback:String)->String:
	if not rows.has(cell): return fallback
	var row:Dictionary=rows[cell]
	match row.kind:
		"soil": return "soil_moist" if clock<int(row.moist_until) else "soil_dry"
		"grass": return "grass"
		"path": return "path"
	return fallback

func stage(cell:Vector3i)->int:
	if not rows.has(cell): return 0
	var row:=settled(rows[cell])
	if row.crop=="": return 0
	var info:=crop_info(row.crop)
	var progress:float=float(row.growth)/float(info.seconds)
	return 1 if progress<0.33 else 2 if progress<0.66 else 3 if progress<1.0 else 4

## Neighbour mask N/E/S/W. Dry and moist soil share connectivity, but
## paths, full blocks and different elevations do not join the furrows.
func edge_mask(cell:Vector3i,probe:Callable)->int:
	if not probe.is_valid(): return 0
	var kind:=surface(cell,str(probe.call(cell)))
	if kind not in ["path","soil_dry","soil_moist"]: return 0
	var mask:=0
	for i:int in range(DIRS.size()):
		var other:=cell+DIRS[i]
		var neighbour:=surface(other,str(probe.call(other)))
		if (kind=="path" and neighbour=="path") or (kind!="path" and neighbour in ["soil_dry","soil_moist"]): mask|=1<<i
	return mask

## Screen drag endpoints are logical surface columns resolved by the
## authoritative picker. Never silently clip a selection or skip a
## protected column: one rejected cell rejects the whole operation.
static func drag(a:Vector2i,b:Vector2i,resolve:Callable)->Array[Vector3i]:
	var result:Array[Vector3i]=[]
	if not resolve.is_valid(): return result
	var lo:=Vector2i(mini(a.x,b.x),mini(a.y,b.y))
	var hi:=Vector2i(maxi(a.x,b.x),maxi(a.y,b.y))
	if absi(lo.x)>=65536 or absi(lo.y)>=65536 or absi(hi.x)>=65536 or absi(hi.y)>=65536: return []
	if (hi.x-lo.x+1)*(hi.y-lo.y+1)>MAX_DRAG: return []
	for z:int in range(lo.y,hi.y+1):
		for x:int in range(lo.x,hi.x+1):
			var p:Variant=resolve.call(Vector2i(x,z))
			if not valid_cell(p) or p.x!=x or p.z!=z: return []
			result.append(p)
	return result

static func halo(cells:Array)->Dictionary:
	var result:Dictionary={}
	for cell:Variant in cells:
		if not valid_cell(cell): return {}
		for offset:Vector3i in [Vector3i.ZERO,Vector3i.UP,Vector3i.DOWN,Vector3i.LEFT,Vector3i.RIGHT,Vector3i.FORWARD,Vector3i.BACK]:
			var section:=STORE.section_of(cell+offset)
			result[STORE.section_key(section.x,section.y,section.z)]=section
	return result

## Probe must provide a current scene receipt, not cached permission:
## ready, allowed (reach/ownership/castle/cave/prop/actor), above_clear,
## dry_land, material, surface, revision, water_available.
## CODEX REVIEW: admission and publication must recheck the original
## terrain transaction's guards, exact revision and inventory before
## modifying any ground shape. No independent editor or save authority.
func plan(cells:Array,action:String,item:String,inventory:Dictionary,equipped:String,probe:Callable,bag:String="",stars:int=0)->Dictionary:
	if not probe.is_valid() or cells.is_empty() or cells.size()>MAX_DRAG or action not in ["till","path","water","plant","harvest","restore"]: return {}
	if action in ["till","path"] and (equipped!="hoe" or int(inventory.get("hoe",0))<1): return {}
	var sections:=halo(cells)
	if sections.is_empty() or sections.size()>MAX_SECTIONS: return {}
	var changes:Dictionary={}
	var receipts:Dictionary={}
	var delta:Dictionary={}
	var new_count:=rows.size()
	for raw:Variant in cells:
		if not valid_cell(raw) or changes.has(raw): return {}
		var cell:Vector3i=raw
		var receipt:Variant=probe.call(cell,action)
		if not receipt is Dictionary or receipt.get("ready")!=true or receipt.get("allowed")!=true or receipt.get("above_clear")!=true or receipt.get("dry_land")!=true or not _integer(receipt.get("revision"),0,MAX_CLOCK): return {}
		var kind:String=surface(cell,str(receipt.get("surface","")))
		# The live terrain receipt must agree with the saved override.
		if kind!=receipt.get("surface") or receipt.get("material") not in ["grass","dirt"]: return {}
		var row:Dictionary=settled(rows[cell]) if rows.has(cell) else _blank("grass",clock)
		var next:Dictionary=row.duplicate(true)
		match action:
			"till","path":
				# Never replace an existing planted crop or original planned
				# path simply by dragging the hoe over it.
				if kind not in ["grass","dirt"]: return {}
				next=_blank("soil" if action=="till" else "path",clock)
				if action=="till" and receipt.get("water_available")==true: next.moist_until=clock+MOIST_SECONDS
			"water":
				if row.kind!="soil" or kind not in ["soil_dry","soil_moist"] or receipt.get("water_available")!=true: return {}
				next.moist_until=clock+MOIST_SECONDS
			"plant":
				if row.kind!="soil" or kind not in ["soil_dry","soil_moist"] or row.crop!="" or not CROPS.has(item): return {}
				next.crop=CROPS[item].crop
				next.growth=0
				delta[item]=int(delta.get(item,0))-1
			"harvest":
				if row.kind!="soil" or row.crop=="" or row.crop=="oak": return {}
				var info:=crop_info(row.crop)
				if int(row.growth)<int(info.seconds): return {}
				var reward:String=info["yield"]
				delta[reward]=int(delta.get(reward,0))+int(info.count)
				next.growth=0
				# Berries regrow from the existing bush; herbs are replanted.
				if row.crop=="herb": next.crop=""
			"restore":
				# CODEX REVIEW: one explicit grass/dirt placement restores the
				# lowered cell to full grass; do not silently consume wood/ore.
				if kind not in ["path","soil_dry","soil_moist"] or row.crop!="" or item not in ["grass","dirt"]: return {}
				next=_blank("grass",clock)
				delta[item]=int(delta.get(item,0))-1
		if not rows.has(cell): new_count+=1
		changes[cell]=next
		receipts[cell]=receipt.duplicate(true)
	if new_count>MAX_PLOTS: return {}
	var next_inventory:=inventory.duplicate()
	for id:String in delta:
		var amount:int=int(next_inventory.get(id,0))+int(delta[id])
		if amount<0: return {}
		next_inventory[id]=amount
	if action=="harvest" and CARRY.used(next_inventory,bag,stars)>CARRY.capacity(bag,stars)+0.0001: return {}
	return {"revision":revision,"clock":clock,"cells":cells.duplicate(),"action":action,"item":item,"receipts":receipts,"changes":changes,"inventory_delta":delta,"sections":sections}

func validate_plan(receipt:Dictionary,inventory:Dictionary,equipped:String,probe:Callable,bag:String="",stars:int=0)->bool:
	if receipt.is_empty() or receipt.get("revision")!=revision or receipt.get("clock")!=clock: return false
	var current:=plan(receipt.get("cells",[]),str(receipt.get("action","")),str(receipt.get("item","")),inventory,equipped,probe,bag,stars)
	return not current.is_empty() and current==receipt

## Call only in the same non-yielding authoritative publication callback
## after validate_plan and successful shape/occupancy publication. Caller
## applies the inventory_delta and same normal RPG checkpoint together.
## If the durable save fails, retain a single pending checkpoint; never
## independently save the garden or replay its reward.
func accept_published(receipt:Dictionary)->bool:
	if receipt.is_empty() or receipt.get("revision")!=revision or receipt.get("clock")!=clock or not receipt.get("changes") is Dictionary: return false
	for cell:Vector3i in receipt.changes: rows[cell]=receipt.changes[cell].duplicate(true)
	revision+=1
	return true

func export_state()->Dictionary:
	var ordered:Array=rows.keys()
	ordered.sort_custom(func(a:Vector3i,b:Vector3i)->bool:
		if a.x!=b.x: return a.x<b.x
		if a.z!=b.z: return a.z<b.z
		return a.y<b.y)
	var data:Array=[]
	for cell:Vector3i in ordered:
		var row:=settled(rows[cell])
		data.append([cell.x,cell.y,cell.z,row.kind,row.crop,row.growth,row.updated,row.moist_until])
	return {"version":VERSION,"clock":clock,"plots":data}

func import_state(raw:Variant)->bool:
	if not raw is Dictionary or not _integer(raw.get("version"),VERSION,VERSION) or not _integer(raw.get("clock"),0,MAX_CLOCK) or not raw.get("plots") is Array or raw.plots.size()>MAX_PLOTS: return false
	var candidate:Dictionary={}
	for row:Variant in raw.plots:
		if not row is Array or row.size()!=8: return false
		if not _integer(row[0],-65535,65535) or not _integer(row[1],-128,128) or not _integer(row[2],-65535,65535): return false
		var cell:=Vector3i(int(row[0]),int(row[1]),int(row[2]))
		if candidate.has(cell) or row[3] not in ["soil","grass","path"] or not row[4] is String: return false
		var crop:String=row[4]
		var info:=crop_info(crop)
		if crop!="" and (row[3]!="soil" or info.is_empty()): return false
		if not _integer(row[5],0,int(info.get("seconds",0))) or not _integer(row[6],0,int(raw.clock)) or not _integer(row[7],0,MAX_CLOCK+MOIST_SECONDS): return false
		if row[3]!="soil" and int(row[7])!=0: return false
		candidate[cell]={"kind":row[3],"crop":crop,"growth":int(row[5]),"updated":int(row[6]),"moist_until":int(row[7])}
	clock=int(raw.clock)
	rows=candidate
	revision+=1
	return true
