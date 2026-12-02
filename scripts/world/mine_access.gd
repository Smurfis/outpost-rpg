extends RefCounted
## Immutable footprint of the current mine. Seals are streamed props.
const PIXELS = preload("res://scripts/voxel/voxel_palette.gd")
var footprint := {}
var roofed := {}
var seal_chunks := {}
var closed := false
var built_steps := 0
var work_order: Array[Vector3i] = []
var height: int

func configure(island, entrance: Vector3, terrain) -> void:
	height = terrain.caves.CORRIDOR_HEIGHT
	var queue: Array[Vector2i] = [Vector2i(floori(entrance.x), floori(entrance.z))]
	footprint[queue[0]] = int(entrance.y)
	var cursor := 0
	while cursor < queue.size():
		var cell := queue[cursor]
		cursor += 1
		var floor_y: int = footprint[cell]
		if terrain.is_solid(cell.x, floor_y + height, cell.y):
			roofed[cell] = floor_y
		for step: Vector2i in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
			var other := cell + step
			if not footprint.has(other) and terrain.caves.has_cave(other.x, other.y):
				footprint[other] = terrain.caves.floor_at(other.x, other.y)
				queue.append(other)
	for cell: Vector2i in roofed:
		var ceiling: int = roofed[cell] + height
		for step: Vector2i in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
			var other := cell + step
			if roofed.has(other):
				continue
			# Both an unroofed passage and a low hillside can expose cave air.
			if footprint.has(other) or terrain.height_at(other.x, other.y) < ceiling:
				var key: Vector2i = island._cell_at(Vector3(cell.x, 0, cell.y))
				if not seal_chunks.has(key):
					seal_chunks[key] = []
				seal_chunks[key].append(cell)
				break

	# Deterministic across chunk reloads and save restoration. Build from the
	# floor upward, so the crew cannot leave unsupported floating planks.
	var gate_cells: Array[Vector2i] = []
	for cells in seal_chunks.values():
		for cell: Vector2i in cells:
			gate_cells.append(cell)
	gate_cells.sort_custom(func(a:Vector2i,b:Vector2i)->bool: return a.x<b.x or (a.x==b.x and a.y<b.y))
	for level in range(height):
		for cell in gate_cells:
			work_order.append(Vector3i(cell.x,int(roofed[cell])+level,cell.y))

func planned_steps()->int:
	return work_order.size()

func restore_steps(value:int)->void:
	built_steps=clampi(value,0,planned_steps())

func refresh_barricades(island)->void:
	for key in seal_chunks:
		if not island._loaded.has(key):
			continue
		var members:Array=island._loaded[key]
		for node in members.duplicate():
			if is_instance_valid(node) and node.has_meta("mine_bulkhead"):
				members.erase(node)
				island.remove_child(node)
				node.queue_free()
		populate(key,island,members)

func blocks_destination(pos: Vector3) -> bool:
	var cell := Vector2i(floori(pos.x), floori(pos.z))
	return closed and roofed.has(cell) and pos.y < float(roofed[cell]) + height

func clear_of_player(pos: Vector3) -> bool:
	# A one-cell margin includes the capsule and either side of a chunk seam.
	var center := Vector2i(floori(pos.x), floori(pos.z))
	for x in range(center.x - 1, center.x + 2):
		for z in range(center.y - 1, center.y + 2):
			var cell := Vector2i(x, z)
			if footprint.has(cell) and pos.y < float(footprint[cell]) + height + 1:
				return false
	return true

func populate(key: Vector2i, island, members: Array) -> void:
	if not seal_chunks.has(key):
		return
	var limit:=planned_steps() if closed else built_steps
	if limit<=0:
		return
	var body:=StaticBody3D.new()
	body.name="MineBulkhead"
	body.set_meta("mine_bulkhead",true)
	body.position=Vector3(key.x,0,key.y)
	var timber:=SurfaceTool.new()
	timber.begin(Mesh.PRIMITIVE_TRIANGLES)
	var box:=BoxShape3D.new()
	box.size=Vector3.ONE
	for i in range(limit):
		var cell:Vector3i=work_order[i]
		if not seal_chunks[key].has(Vector2i(cell.x,cell.z)):
			continue
		var center:=Vector3(cell.x-key.x+0.5,cell.y+0.5,cell.z-key.y+0.5)
		var shape:=CollisionShape3D.new()
		shape.shape=box
		shape.position=center
		body.add_child(shape)
		PIXELS.box(timber,center-Vector3.UP*0.25,Vector3(1,0.5,1),11,8)
		PIXELS.box(timber,center+Vector3.UP*0.25,Vector3(1,0.5,1),11,8)
	if body.get_child_count()==0:
		body.free()
		return
	body.add_child(PIXELS.as_instance(timber,"Mine barricade timbers"))
	island.add_child(body)
	members.append(body)
