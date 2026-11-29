extends SceneTree
const LIGHTING = preload("res://scripts/world/voxel_face_lighting.gd")
const CITY = preload("res://scripts/world/city_lab_mesher.gd")
const TERRAIN = preload("res://scripts/world/expansion_chunk_mesh.gd")
const DATA = preload("res://scripts/world/expansion_terrain_data.gd")
var failures := 0

func check(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
		push_error(label)

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	check(LIGHTING.accessibility(false,false,false)==3,"isolated corner should be open")
	check(LIGHTING.accessibility(true,false,false)==2,"single side should reduce accessibility")
	check(LIGHTING.accessibility(true,true,false)==0,"two sides should fully occlude corner")
	var blocks := {Vector3i.ZERO:2}
	check(LIGHTING.signature(blocks,Vector3i.ZERO,2)==255,"isolated top corners must be bright")
	blocks[Vector3i(-1,1,0)] = 2
	blocks[Vector3i(0,1,-1)] = 2
	blocks[Vector3i(-1,1,-1)] = 2
	check(LIGHTING.unpack(LIGHTING.signature(blocks,Vector3i.ZERO,2),0)==0,"concave top corner must darken")
	check(LIGHTING.unpack(LIGHTING.signature(blocks,Vector3i.ZERO,2),2)==3,"convex opposite corner must remain open")
	var mesher := CITY.new()
	var isolated := mesher.rectangles({Vector3i.ZERO:2},[Vector3i.ZERO],Vector3i.ZERO)
	check(isolated.quads.size()==6 and isolated.exposed==6,"isolated cube face count")
	var mesh: ArrayMesh = mesher.build_mesh(isolated)
	var arrays: Array = mesh.surface_get_arrays(0)
	var colors: PackedColorArray = arrays[Mesh.ARRAY_COLOR]
	check(colors.size()==36 and is_equal_approx(colors[0].a,1.0),"mesh must retain alpha accessibility")
	var border := {Vector3i(15,0,0):2,Vector3i(16,0,0):2}
	var first := mesher.rectangles(border,[Vector3i(15,0,0)],Vector3i.ZERO)
	check(first.exposed==5,"cross-section neighbour should hide shared face")
	var terrain := TERRAIN.new()
	var cells := {Vector2i.ZERO:{"height":1},Vector2i(-1,0):{"height":3},Vector2i(0,-1):{"height":3},Vector2i(-1,-1):{"height":3}}
	var corner: Array = terrain._top_ao(cells,0,0,1)
	check(corner[0]==0 and corner[2]==3,"column AO must sample outside top face and diagonal")
	var data := DATA.new(64012)
	var sample := data.column(-7172,-8228)
	check(data.painted_color(sample,0.1) != data.painted_color(sample,0.9),"regional palette must have a measurable colour range")
	check(data.painted_color(sample,0.1) == DATA.new(64012).painted_color(DATA.new(64012).column(-7172,-8228),0.1),"regional palette must be deterministic")
	print("VOXEL SHADER LIGHTING RESULT: %d failures" % failures)
	quit(0 if failures==0 else 1)
