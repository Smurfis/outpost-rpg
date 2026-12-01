extends RefCounted
const CATALOG=preload("res://scripts/world/voxel_block_catalog.gd")
const MAX_VOLUME:=128

## A bare comma list is equally weighted. Explicit percentages must sum to
## 100, and all terms must be weighted. No implicit material substitutions.
static func pattern(raw:String)->Array:
	var result:Array=[]
	var total:=0.0
	var weighted:=raw.contains("%")
	for piece in raw.split(",",true):
		var token:=piece.strip_edges()
		var parts:=token.split("%",true)
		var weight:=1.0
		var name:=token
		if weighted:
			if parts.size()!=2 or not parts[0].is_valid_float():
				return []
			weight=parts[0].to_float()
			name=parts[1].strip_edges()
			if not is_finite(weight) or weight<=0.0 or weight>100.0:
				return []
		var id:=CATALOG.command_id(name)
		if id<0:
			return []
		result.append({"id":id,"weight":weight})
		total+=weight
	if result.is_empty() or (weighted and absf(total-100.0)>0.0001):
		return []
	for entry in result:
		entry.weight=float(entry.weight)/total
	return result

static func choose(entries:Array,cell:Vector3i,seed:int=0)->int:
	var fraction:=float(posmod(hash([cell,seed]),1000000))/1000000.0
	for entry in entries:
		fraction-=float(entry.weight)
		if fraction<0.0:
			return entry.id
	return entries.back().id

static func bounds(a:Vector3i,b:Vector3i)->Dictionary:
	var lo:=Vector3i(mini(a.x,b.x),mini(a.y,b.y),mini(a.z,b.z))
	var hi:=Vector3i(maxi(a.x,b.x),maxi(a.y,b.y),maxi(a.z,b.z))
	var size:=hi-lo+Vector3i.ONE
	return {"lo":lo,"hi":hi,"size":size,"volume":size.x*size.y*size.z}

static func speed(raw:String)->float:
	if not raw.is_valid_float():
		return -1.0
	var value:=raw.to_float()
	return value if is_finite(value) and value>=1.0 and value<=10.0 else -1.0
