extends RefCounted
## Compact 16-cube occupancy with exact signed 64-bit global addresses.
## Vector3i convenience calls are for nearby/local blocks only: Godot stores
## its components as 32-bit ints. Far-world callers use the *_xyz methods.
const SIZE := 16
const VOLUME := SIZE * SIZE * SIZE
const AIR := 0

var city_floors: Dictionary = {} # Immutable city presentation metadata; not saved.
var generated: Dictionary = {} # Exact "sx:sy:sz" -> uniform or PackedByteArray.
var temporary_air: Dictionary = {} # Section -> sparse removed indices; never serialized.
var edits: Dictionary = {} # Exact section key -> sparse linear-index palette IDs.
var surface_shapes:Dictionary={} # Sparse logical shape metadata; serialized with the RPG checkpoint, not the material journal.
var dirty: Dictionary = {} # Exact section keys needing mesh/collision refresh.

static func section_coord(value: int) -> int:
	return value >> 4

static func section_key(sx: int, sy: int, sz: int) -> String:
	return "%d:%d:%d" % [sx, sy, sz]

static func section_key_at(x: int, y: int, z: int) -> String:
	return section_key(x >> 4, y >> 4, z >> 4)

static func section_of(block: Vector3i) -> Vector3i:
	return Vector3i(block.x >> 4, block.y >> 4, block.z >> 4)

static func local_index_xyz(x: int, y: int, z: int) -> int:
	return ((y & 15) * SIZE + (z & 15)) * SIZE + (x & 15)

static func local_index(block: Vector3i) -> int:
	return local_index_xyz(block.x, block.y, block.z)

static func block_at(section: Vector3i, index: int) -> Vector3i:
	return section * SIZE + Vector3i(index & 15, index >> 8, (index >> 4) & 15)

func set_generated_uniform(section: Vector3i, material_id: int) -> bool:
	return set_generated_uniform_xyz(section.x, section.y, section.z, material_id)

func set_generated_uniform_xyz(sx: int, sy: int, sz: int, material_id: int) -> bool:
	if material_id < 0 or material_id > 255:
		return false
	generated[section_key(sx, sy, sz)] = {"uniform": material_id}
	_mark_with_neighbours(sx, sy, sz)
	return true

func set_generated_dense(section: Vector3i, cells: PackedByteArray) -> bool:
	return set_generated_dense_xyz(section.x, section.y, section.z, cells)

func set_generated_dense_xyz(sx: int, sy: int, sz: int, cells: PackedByteArray) -> bool:
	if cells.size() != VOLUME:
		return false
	var first := int(cells[0])
	var uniform := true
	for value in cells:
		if int(value) != first:
			uniform = false
			break
	generated[section_key(sx, sy, sz)] = {"uniform": first} if uniform else {"data": cells.duplicate()}
	_mark_with_neighbours(sx, sy, sz)
	return true

func generated_at(block: Vector3i) -> int:
	return generated_at_xyz(block.x, block.y, block.z)

func generated_at_xyz(x: int, y: int, z: int) -> int:
	var key := section_key_at(x, y, z)
	if not generated.has(key):
		return AIR
	var snapshot: Dictionary = generated[key]
	return int(snapshot["uniform"]) if snapshot.has("uniform") else int((snapshot["data"] as PackedByteArray)[local_index_xyz(x, y, z)])

func voxel_at(block: Vector3i) -> int:
	return voxel_at_xyz(block.x, block.y, block.z)

func voxel_at_xyz(x: int, y: int, z: int) -> int:
	var key := section_key_at(x, y, z)
	var index := local_index_xyz(x, y, z)
	if temporary_air.has(key) and temporary_air[key].has(index): return AIR
	return base_at_xyz(x,y,z)

func base_at_xyz(x: int,y: int,z: int) -> int:
	var key := section_key_at(x,y,z)
	var index := local_index_xyz(x,y,z)
	if edits.has(key) and (edits[key] as Dictionary).has(index):
		return int((edits[key] as Dictionary)[index])
	return generated_at_xyz(x, y, z)

func has_temporary(block: Vector3i) -> bool:
	return temporary_air.get(section_key_at(block.x,block.y,block.z),{}).has(local_index(block))

func set_temporary(block: Vector3i,remove: bool) -> void:
	var key:=section_key_at(block.x,block.y,block.z)
	var index:=local_index(block)
	var row: Dictionary=temporary_air.get(key,{})
	if remove: row[index]=true
	else: row.erase(index)
	if row.is_empty(): temporary_air.erase(key)
	else: temporary_air[key]=row
	_mark_block_and_boundary(block.x,block.y,block.z)

func set_edit(block: Vector3i, material_id: int) -> bool:
	return set_edit_xyz(block.x, block.y, block.z, material_id)

func set_edit_xyz(x: int, y: int, z: int, material_id: int) -> bool:
	if material_id < 0 or material_id > 255:
		return false
	var key := section_key_at(x, y, z)
	var index := local_index_xyz(x, y, z)
	var changes: Dictionary = edits.get(key, {})
	if material_id == generated_at_xyz(x, y, z):
		changes.erase(index)
	else:
		changes[index] = material_id
	if changes.is_empty():
		edits.erase(key)
	else:
		edits[key] = changes
	_mark_block_and_boundary(x, y, z)
	return true

func remove_generated(section: Vector3i) -> void:
	remove_generated_xyz(section.x, section.y, section.z)

func remove_generated_xyz(sx: int, sy: int, sz: int) -> void:
	city_floors.erase(section_key(sx,sy,sz))
	if generated.erase(section_key(sx, sy, sz)):
		_mark_with_neighbours(sx, sy, sz)

func take_dirty() -> Array[String]:
	var result: Array[String] = []
	for key: String in dirty:
		result.append(key)
	dirty.clear()
	return result

func _mark_with_neighbours(sx: int, sy: int, sz: int) -> void:
	dirty[section_key(sx, sy, sz)] = true
	for offset in [[-1, 0, 0], [1, 0, 0], [0, -1, 0], [0, 1, 0], [0, 0, -1], [0, 0, 1]]:
		dirty[section_key(sx + offset[0], sy + offset[1], sz + offset[2])] = true

func _mark_block_and_boundary(x: int, y: int, z: int) -> void:
	var sx := x >> 4
	var sy := y >> 4
	var sz := z >> 4
	dirty[section_key(sx, sy, sz)] = true
	if (x & 15) == 0: dirty[section_key(sx - 1, sy, sz)] = true
	if (x & 15) == 15: dirty[section_key(sx + 1, sy, sz)] = true
	if (y & 15) == 0: dirty[section_key(sx, sy - 1, sz)] = true
	if (y & 15) == 15: dirty[section_key(sx, sy + 1, sz)] = true
	if (z & 15) == 0: dirty[section_key(sx, sy, sz - 1)] = true
	if (z & 15) == 15: dirty[section_key(sx, sy, sz + 1)] = true

func serialise_edits() -> Array:
	var records: Array = []
	for key: String in edits:
		var parts := key.split(":")
		for index: int in (edits[key] as Dictionary):
			records.append([int(parts[0]), int(parts[1]), int(parts[2]), index, int(edits[key][index])])
	records.sort_custom(func(a: Array, b: Array) -> bool:
		for axis in 4:
			if a[axis] != b[axis]:
				return a[axis] < b[axis]
		return false)
	return records

func load_edits(records: Variant) -> bool:
	if not records is Array:
		return false
	var candidate: Dictionary = {}
	for record in records:
		if not record is Array or record.size() != 5:
			return false
		for value in record:
			if typeof(value) != TYPE_INT:
				return false
		var key := section_key(record[0], record[1], record[2])
		var index: int = record[3]
		var material_id: int = record[4]
		if index < 0 or index >= VOLUME or material_id < 0 or material_id > 255:
			return false
		var changes: Dictionary = candidate.get(key, {})
		if changes.has(index):
			return false
		changes[index] = material_id
		candidate[key] = changes
	# Validation is atomic; removed old edits and seam neighbours also dirty.
	for old_key: String in edits:
		var old := old_key.split(":")
		_mark_with_neighbours(int(old[0]), int(old[1]), int(old[2]))
	edits = candidate
	for key: String in edits:
		var coords := key.split(":")
		_mark_with_neighbours(int(coords[0]), int(coords[1]), int(coords[2]))
	return true

func estimated_bytes() -> int:
	var result := 0
	for snapshot: Dictionary in generated.values():
		result += 1 if snapshot.has("uniform") else VOLUME
	for changes: Dictionary in edits.values():
		result += changes.size() * 16
	return result

# Region-local persistence operations. Only the requested horizontal
# 256-block page is replaced; other resident edits and generated occupancy
# remain untouched. The caller must flush dirty pages before eviction and
# retire any live meshes/colliders before unloading their edit page.
static func _region_section(value:int)->int:
	if value>=0: return value>>4
	return -((-(value+1))>>4)-1

static func _section_in_region(sx:int,sz:int,rx:int,rz:int)->bool:
	return _region_section(sx)==rx and _region_section(sz)==rz

func serialise_region_edits(rx:int,rz:int)->Array:
	var records:Array=[]
	for key:String in edits:
		var parts:=key.split(":")
		var sx:int=int(parts[0])
		var sy:int=int(parts[1])
		var sz:int=int(parts[2])
		if not _section_in_region(sx,sz,rx,rz): continue
		for index:int in (edits[key] as Dictionary):
			records.append([sx,sy,sz,index,int(edits[key][index])])
	records.sort_custom(func(a:Array,b:Array)->bool:
		for axis in range(4):
			if a[axis]!=b[axis]: return a[axis]<b[axis]
		return false)
	return records

func replace_region_edits(rx:int,rz:int,records:Variant)->bool:
	if not records is Array: return false
	var candidate:Dictionary={}
	for row in records:
		if not row is Array or row.size()!=5: return false
		for value in row:
			if not value is int: return false
		# Section coordinates must be addressable by a signed block integer.
		for axis in range(3):
			if row[axis]<-576460752303423488 or row[axis]>576460752303423487: return false
		if not _section_in_region(row[0],row[2],rx,rz): return false
		if row[3]<0 or row[3]>=VOLUME or row[4]<0 or row[4]>255: return false
		var key:String=section_key(row[0],row[1],row[2])
		var changes:Dictionary=candidate.get(key,{})
		if changes.has(row[3]): return false
		changes[row[3]]=row[4]
		candidate[key]=changes
	# Validate the full replacement before touching live edits.
	for key:String in edits.keys():
		var parts:=key.split(":")
		var sx:int=int(parts[0])
		var sy:int=int(parts[1])
		var sz:int=int(parts[2])
		if not _section_in_region(sx,sz,rx,rz): continue
		edits.erase(key)
		_mark_with_neighbours(sx,sy,sz)
	for key:String in candidate:
		edits[key]=candidate[key]
		var parts:=key.split(":")
		_mark_with_neighbours(int(parts[0]),int(parts[1]),int(parts[2]))
	return true
