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

# Exact position wire format: signed cell strings plus a bounded fractional
# offset. World coordinates never pass through a floating-point Vector3.
# The offset is always relative to the mathematical floor, including negatives.
static func encode_position(local:Vector3,origin:Array)->Dictionary:
	var cell:Array=logical_cell(local,origin)
	if cell.is_empty(): return {}
	var fraction:Vector3=local-local.floor()
	return {"cell":encode_cell(cell),"fraction":[fraction.x,fraction.y,fraction.z]}

static func decode_position(raw:Variant)->Dictionary:
	if not raw is Dictionary or not raw.get("fraction") is Array or raw.fraction.size()!=3: return {}
	var cell:Array=decode_cell(raw.get("cell"))
	if cell.is_empty(): return {}
	for component in raw.fraction:
		if typeof(component) not in [TYPE_INT,TYPE_FLOAT] or not is_finite(float(component)) or float(component)<0.0 or float(component)>=1.0: return {}
	var fraction:=Vector3(float(raw.fraction[0]),float(raw.fraction[1]),float(raw.fraction[2]))
	# Float32 rounding must never move the fraction into another cell.
	if fraction.x>=1.0 or fraction.y>=1.0 or fraction.z>=1.0: return {}
	return {"cell":cell,"fraction":fraction}

static func position_in_frame(raw:Variant,origin:Array)->Vector3:
	var decoded:Dictionary=decode_position(raw)
	if decoded.is_empty(): return Vector3.INF
	var local:Vector3=local_position(decoded.cell,origin)
	return local+decoded.fraction if local.is_finite() else Vector3.INF

# Compute section addresses from small local positions before adding the
# exact origin. Never multiply an absolute coordinate into a Vector3.
static func swept_sections(at:Vector3,target:Vector3,origin:Array,radius:float=0.40,headroom:float=2.9)->Array:
	if not at.is_finite() or not target.is_finite() or at.distance_to(target)>8.0 or radius<0.0 or radius>1.0 or headroom<0.0 or headroom>4.0: return []
	var lo:Vector3=at.min(target)-Vector3(radius,1.1,radius)
	var hi:Vector3=at.max(target)+Vector3(radius,headroom,radius)
	var a:Array=logical_cell(lo,origin)
	var b:Array=logical_cell(hi,origin)
	if a.is_empty() or b.is_empty(): return []
	var sections:Array=[]
	for z in range(a[2]>>4,(b[2]>>4)+1):
		for x in range(a[0]>>4,(b[0]>>4)+1):
			for y in range(a[1]>>4,(b[1]>>4)+1):
				sections.append([x,y,z])
	return sections

# Compatibility bridge for legacy RPG systems still using Vector3/Vector2i
# logical coordinates. Only the current bounded world is representable here;
# the exact address API above remains authoritative for far regions.
const LEGACY_BRIDGE_LIMIT:int=65536

static func legacy_world_position(local:Vector3,origin:Array)->Vector3:
	if origin==[0,0,0]: return local
	var cell:Array=logical_cell(local,origin)
	if cell.is_empty(): return Vector3.INF
	for value:int in cell:
		if absi(value)>=LEGACY_BRIDGE_LIMIT: return Vector3.INF
	return Vector3(cell[0],cell[1],cell[2])+(local-local.floor())

static func legacy_local_position(world:Vector3,origin:Array)->Vector3:
	if origin==[0,0,0]: return world
	if not world.is_finite() or absf(world.x)>=LEGACY_BRIDGE_LIMIT or absf(world.y)>=LEGACY_BRIDGE_LIMIT or absf(world.z)>=LEGACY_BRIDGE_LIMIT: return Vector3.INF
	var cell:Array=[floori(world.x),floori(world.y),floori(world.z)]
	var local:Vector3=local_position(cell,origin)
	return local+(world-world.floor()) if local.is_finite() else Vector3.INF
