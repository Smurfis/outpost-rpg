extends RefCounted
## Exact logical coordinates for the real RPG's future floating origin.
## Never convert a distant coordinate into Vector3 before subtraction.
const LIMIT:int=999999999900000
const REGION:int=256
const LOCAL_LIMIT:int=8192

static func valid_cell(cell:Variant)->bool:
	if not cell is Array or cell.size()!=3: return false
	for value in cell:
		if not value is int or value < -LIMIT or value > LIMIT: return false
	return true

static func region_origin(cell:Array)->Array:
	if not valid_cell(cell): return []
	return [(int(cell[0])>>8)<<8,0,(int(cell[2])>>8)<<8]

static func local_position(cell:Array,origin:Array)->Vector3:
	if not valid_cell(cell) or not valid_cell(origin): return Vector3.INF
	var dx:int=cell[0]-origin[0]
	var dy:int=cell[1]-origin[1]
	var dz:int=cell[2]-origin[2]
	if absi(dx)>LOCAL_LIMIT or absi(dy)>LOCAL_LIMIT or absi(dz)>LOCAL_LIMIT: return Vector3.INF
	return Vector3(dx,dy,dz)

static func logical_cell(local:Vector3,origin:Array)->Array:
	if not local.is_finite() or not valid_cell(origin): return []
	if absf(local.x)>LOCAL_LIMIT or absf(local.y)>LOCAL_LIMIT or absf(local.z)>LOCAL_LIMIT: return []
	var result:Array=[origin[0]+floori(local.x),origin[1]+floori(local.y),origin[2]+floori(local.z)]
	return result if valid_cell(result) else []

static func shifted_position(local:Vector3,old_origin:Array,new_origin:Array)->Vector3:
	var cell:Array=logical_cell(local,old_origin)
	if cell.is_empty(): return Vector3.INF
	var result:Vector3=local_position(cell,new_origin)
	return result+(local-local.floor()) if result.is_finite() else Vector3.INF

static func encode_cell(cell:Array)->Array:
	if not valid_cell(cell): return []
	return [str(cell[0]),str(cell[1]),str(cell[2])]

static func decode_cell(raw:Variant)->Array:
	if not raw is Array or raw.size()!=3: return []
	var cell:Array=[]
	for value in raw:
		if not value is String or value.length()>16 or not value.is_valid_int() or str(int(value))!=value: return []
		cell.append(int(value))
	return cell if valid_cell(cell) else []
