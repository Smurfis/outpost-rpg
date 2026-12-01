extends Node3D
## Native profile only: no collision, gameplay, saves or map discovery.
## Never use the legacy continental height formula for this generator.
const CATALOG = preload("res://scripts/world/voxel_block_catalog.gd")
const TILE := 16
const STRIDE := 4
const RADIUS := 7
const MAX_TILES := 72
const INTERVAL := 0.15
const WORLD_HALF := 1048576
var source
var reserved: Array[Rect2i]=[]
var nodes := {}
var resident := {}
var native_blocks := {}
var block_size := 16
var clock := 0.0
var builds := 0
var peak_build_usec := 0
var material: StandardMaterial3D

static func tile_at(x: float,z: float) -> Vector2i:
	return Vector2i(floori(x/TILE),floori(z/TILE))

static func tile_rect(tile: Vector2i) -> Rect2i:
	return Rect2i(tile*TILE,Vector2i.ONE*TILE)

static func requested_rect(at: Vector3,distance: int,mesh_size: int) -> Rect2i:
	# Conservative full column reservation, including one mesh-block margin.
	var reach := distance+mesh_size
	var lo := Vector2i(floori(at.x)-reach,floori(at.z)-reach)
	var hi := Vector2i(ceili(at.x)+reach+1,ceili(at.z)+reach+1)
	return Rect2i(lo,hi-lo)

func configure(profile,terrain: Node,footprints: Array[Rect2i]) -> bool:
	if not terrain.has_signal("mesh_block_entered") or not terrain.has_signal("mesh_block_exited"):
		return false
	block_size=int(terrain.get("mesh_block_size"))
	if block_size not in [16,32]:
		return false
	source=profile
	reserved=footprints.duplicate()
	material=StandardMaterial3D.new()
	material.vertex_color_use_as_albedo=true
	material.roughness=1.0
	terrain.connect("mesh_block_entered",_entered)
	terrain.connect("mesh_block_exited",_exited)
	return true

func _block_tiles(block: Vector3i) -> Array[Vector2i]:
	var result: Array[Vector2i]=[]
	var lo := tile_at(block.x*block_size,block.z*block_size)
	for z in range(block_size/TILE):
		for x in range(block_size/TILE):
			result.append(lo+Vector2i(x,z))
	return result

func _entered(block: Vector3i) -> void:
	if native_blocks.has(block):
		return
	native_blocks[block]=true
	for tile in _block_tiles(block):
		resident[tile]=int(resident.get(tile,0))+1
		_retire(tile)

func _exited(block: Vector3i) -> void:
	if not native_blocks.has(block):
		return
	native_blocks.erase(block)
	for tile in _block_tiles(block):
		var count := int(resident.get(tile,0))-1
		if count<=0:
			resident.erase(tile)
		else:
			resident[tile]=count

func _retire(tile: Vector2i) -> void:
	if not nodes.has(tile):
		return
	var node: MeshInstance3D=nodes[tile]
	node.hide()
	node.queue_free()
	nodes.erase(tile)

func clear() -> void:
	for tile: Vector2i in nodes.keys():
		_retire(tile)
	clock=0.0

func _blocked(tile: Vector2i,request: Rect2i,edited: Dictionary) -> bool:
	if resident.has(tile) or edited.has(tile):
		return true
	var rect := tile_rect(tile)
	if request.intersects(rect):
		return true
	for footprint: Rect2i in reserved:
		if footprint.intersects(rect):
			return true
	return false

func _site_blocked(tile: Vector2i) -> bool:
	var at := tile*TILE
	return not source.sites_for_block(Vector3i(at.x,-64,at.y),Vector3i(TILE,128,TILE)).is_empty()

static func mesh_arrays(profile,tile: Vector2i) -> Array:
	# Shared world-coordinate four-block sample lattice. All adjacent
	# proxy tiles have identical edge vertices; no variable-stride T joins.
	var vertices:=PackedVector3Array()
	var colors:=PackedColorArray()
	var normals:=PackedVector3Array()
	var indices:=PackedInt32Array()
	var width := TILE/STRIDE+1
	var at := tile*TILE
	for z in range(0,TILE+1,STRIDE):
		for x in range(0,TILE+1,STRIDE):
			var column: Vector3i=profile.column(at.x+x,at.y+z)
			vertices.append(Vector3(x,column.x,z))
			colors.append(CATALOG.tint(column.y))
			normals.append(Vector3.UP)
	for z in range(width-1):
		for x in range(width-1):
			var a: int=x+z*width
			var b:=a+1
			var c: int=b+width
			var d: int=a+width
			indices.append_array(PackedInt32Array([a,b,c,a,c,d]))
	var arrays: Array=[]
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX]=vertices
	arrays[Mesh.ARRAY_COLOR]=colors
	arrays[Mesh.ARRAY_NORMAL]=normals
	arrays[Mesh.ARRAY_INDEX]=indices
	return arrays

func _build(tile: Vector2i) -> void:
	var started:=Time.get_ticks_usec()
	var mesh:=ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,mesh_arrays(source,tile))
	var node:=MeshInstance3D.new()
	node.mesh=mesh
	node.material_override=material
	node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.position=Vector3(tile.x*TILE,0,tile.y*TILE)
	add_child(node)
	nodes[tile]=node
	builds+=1
	peak_build_usec=maxi(peak_build_usec,Time.get_ticks_usec()-started)

func tick(delta: float,at: Vector3,viewer_at: Vector3,distance: int,enabled: bool,edited: Dictionary) -> void:
	if not enabled or source==null or at.distance_to(viewer_at)>2.0:
		if not nodes.is_empty():
			clear()
		return
	var center := tile_at(at.x,at.z)
	var request := requested_rect(viewer_at,distance,block_size)
	# Retire on every tick, independent of the slow allocation budget.
	for tile: Vector2i in nodes.keys():
		if maxi(absi(tile.x-center.x),absi(tile.y-center.y))>RADIUS or _blocked(tile,request,edited):
			_retire(tile)
	clock+=delta
	if clock<INTERVAL or nodes.size()>=MAX_TILES:
		return
	clock=0.0
	var candidates: Array[Vector2i]=[]
	for z in range(-RADIUS,RADIUS+1):
		for x in range(-RADIUS,RADIUS+1):
			var tile := center+Vector2i(x,z)
			var rect:=tile_rect(tile)
			if rect.position.x< -WORLD_HALF or rect.position.y< -WORLD_HALF or rect.end.x>WORLD_HALF or rect.end.y>WORLD_HALF:
				continue
			if nodes.has(tile) or _blocked(tile,request,edited):
				continue
			candidates.append(tile)
	candidates.sort_custom(func(a: Vector2i,b: Vector2i)->bool:
		var da: int=(a-center).length_squared()
		var db: int=(b-center).length_squared()
		return da<db if da!=db else (a.x<b.x if a.x!=b.x else a.y<b.y))
	for tile: Vector2i in candidates:
		if _site_blocked(tile):
			continue
		_build(tile)
		break

func stats() -> Dictionary:
	return {"tiles":nodes.size(),"resident_columns":resident.size(),"builds":builds,"peak_build_usec":peak_build_usec,"triangles":nodes.size()*32}
