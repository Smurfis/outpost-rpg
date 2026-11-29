extends SceneTree
const STORE = preload("res://scripts/world/voxel_section_store.gd")
const MESHER = preload("res://scripts/world/voxel_section_mesher.gd")
var failures := 0

func check(condition: bool, message: String) -> void:
	if not condition:
		failures += 1
		push_error(message)

func _initialize() -> void:
	var store := STORE.new()
	var mesher := MESHER.new()
	var far_x: int = -1000000000000000
	var far_z: int = 1000000000000000
	check(STORE.section_of(Vector3i(-1, -16, 16)) == Vector3i(-1, -1, 1), "negative section seam")
	check(STORE.section_coord(far_x) == -62500000000000 and STORE.section_coord(far_z) == 62500000000000, "exact distant signed section")
	check(STORE.section_key_at(far_x, -17, far_z) == "-62500000000000:-2:62500000000000", "exact far section key")
	check(store.set_generated_uniform(Vector3i.ZERO, 0), "empty section")
	check(store.estimated_bytes() == 1, "empty section compactness")
	var cells := PackedByteArray()
	cells.resize(STORE.VOLUME)
	cells[STORE.local_index(Vector3i(15, 0, 0))] = 3
	check(store.set_generated_dense(Vector3i.ZERO, cells), "dense section accepted")
	cells[STORE.local_index(Vector3i(15, 0, 0))] = 0
	check(store.voxel_at(Vector3i(15, 0, 0)) == 3, "generated snapshot immutable")
	check(store.set_generated_uniform(Vector3i(1, 0, 0), 0), "adjacent empty section")
	check(store.set_edit(Vector3i(16, 0, 0), 3), "cross-section edit")
	check(store.voxel_at(Vector3i(16, 0, 0)) == 3 and store.generated_at(Vector3i(16, 0, 0)) == 0, "edit overlays immutable terrain")
	var left: Dictionary = mesher.build_data(store, Vector3i.ZERO)
	var right: Dictionary = mesher.build_data(store, Vector3i(1, 0, 0))
	check(left.exposed == 5 and right.exposed == 5, "cross-section internal faces culled")
	check(left.quads.size() == 5 and right.quads.size() == 5, "single-block face reconstruction")
	var mesh: ArrayMesh = mesher.publish_mesh(left)
	var shape: ConcavePolygonShape3D = mesher.publish_collision(mesh)
	check(mesh != null and mesh.get_surface_count() == 1 and shape != null and shape.get_faces().size() == 30, "matching visible mesh and collision")
	var dirty: Array[String] = store.take_dirty()
	check(dirty.has(STORE.section_key(0, 0, 0)) and dirty.has(STORE.section_key(1, 0, 0)), "seam neighbours marked dirty")
	check(store.take_dirty().is_empty(), "dirty set consumed")
	var receipt: Array = store.serialise_edits()
	var reload := STORE.new()
	check(reload.set_generated_uniform(Vector3i(1, 0, 0), 0), "reload generated base")
	check(reload.load_edits(receipt) and reload.voxel_at(Vector3i(16, 0, 0)) == 3, "sparse edit round trip")
	check(not reload.load_edits([[1, 0, 0, -1, 3]]) and reload.voxel_at(Vector3i(16, 0, 0)) == 3, "bad receipt rejected atomically")
	check(store.set_edit(Vector3i(16, 0, 0), 0) and store.serialise_edits().is_empty(), "reverting to generated base removes edit")
	check(mesher.build_data(store, Vector3i.ZERO).exposed == 6, "removed neighbour restores exposed face")
	store.set_generated_uniform_xyz(STORE.section_coord(far_x), -2, STORE.section_coord(far_z), 0)
	check(store.set_edit_xyz(far_x, -17, far_z, 3) and store.voxel_at_xyz(far_x, -17, far_z) == 3, "far voxel edit addresses exact section")
	check(mesher.build_data_xyz(store, STORE.section_coord(far_x), -2, STORE.section_coord(far_z)).exposed == 6, "far local mesh reconstructs exact-address faces")
	var far_reload := STORE.new()
	far_reload.set_generated_uniform_xyz(STORE.section_coord(far_x), -2, STORE.section_coord(far_z), 0)
	check(far_reload.load_edits(store.serialise_edits()) and far_reload.voxel_at_xyz(far_x, -17, far_z) == 3, "far sparse edit receipt retains exact identity")
	print("VOXEL SECTION RESULT: %d failures" % failures)
	quit(0 if failures == 0 else 1)
