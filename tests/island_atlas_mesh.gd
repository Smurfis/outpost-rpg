extends SceneTree
const BUILDER = preload("res://scripts/world/island_atlas_mesh.gd")
const STORE = preload("res://scripts/world/voxel_section_store.gd")

func _initialize() -> void:
	var tiles := PackedInt32Array()
	var heights := PackedInt32Array()
	tiles.resize(256)
	heights.resize(256)
	heights.fill(1)
	for x in 5:
		tiles[x] = [0,16,17,5,6][x]
	var edits := {STORE.local_index(Vector3i(4,0,0)): 7}
	var data := {"section":[0,0,0],"quads":[
		[Vector3i(2,0,0),0,0,5,1],
		[Vector3i(0,0,2),0,0,1,1],
		[Vector3i(3,2,2),0,0,1,1]],
		"island_top_tiles":tiles,"island_heights":heights,"island_edits":edits}
	var mesh := BUILDER.build(data)
	if mesh == null:
		_fail("Mesh was not published")
		return
	var arrays := mesh.surface_get_arrays(0)
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var uv2: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV2]
	if vertices.size() != 42 or uv2.size() != vertices.size():
		_fail("Unexpected face count")
		return
	for i in 5:
		var expected: int = [0,16,17,5,11][i]
		for j in 6:
			if int(uv2[i*6+j].x) != expected:
				_fail("Grass, sand, path or edited wood tile mismatch")
				return
	for i in range(30,42):
		if int(uv2[i].x) != 4:
			_fail("Rock wall or cave underside tile mismatch")
			return
	print("ISLAND ATLAS MESH PASS")
	quit(0)

func _fail(message: String) -> void:
	push_error("ISLAND ATLAS MESH FAIL: " + message)
	quit(1)
