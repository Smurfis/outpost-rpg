extends SceneTree
const WORLD = preload("res://scripts/world/expansion_voxel_world.gd")
const STORE = preload("res://scripts/world/voxel_section_store.gd")
var failed := 0

func check(ok: bool, message: String) -> void:
	if not ok:
		failed += 1
		push_error(message)

func _initialize() -> void:
	var a := WORLD.new(64012)
	var b := WORLD.new(64012)
	var h: int = int(a.terrain.column(0, 0)["height"])
	check(a.voxel_at(Vector3i(0, h, 0)) == 0 and a.voxel_at(Vector3i(0, h - 1, 0)) != 0, "surface height matches generated occupancy")
	var cave := Vector3i(0, h - 4, 0)
	var neighbour := cave + Vector3i.RIGHT
	check(a.voxel_at(cave) == 3 and a.voxel_at(neighbour) == 3, "deep rock is physically solid")
	var section := STORE.section_of(cave)
	a.prepare_mesh_data(section)
	var affected: Dictionary = {section: true}
	for direction in [Vector3i.LEFT, Vector3i.RIGHT, Vector3i.UP, Vector3i.DOWN, Vector3i.FORWARD, Vector3i.BACK]:
		affected[STORE.section_of(cave + direction)] = true
	var before_faces := 0
	for key: Vector3i in affected:
		before_faces += int(a.prepare_mesh_data(key).exposed)
	check(a.set_edit(cave, 0) and a.voxel_at(cave) == 0, "carved underground air overlays rock")
	check(a.voxel_at(cave + Vector3i.UP) != 0 and a.voxel_at(cave + Vector3i.DOWN) != 0, "carved cavity retains roof and floor")
	var after: Dictionary = a.prepare_mesh_data(section)
	var after_faces := 0
	for key: Vector3i in affected:
		after_faces += int(a.prepare_mesh_data(key).exposed)
	check(after_faces == before_faces + 6, "carving reconstructs six buried faces across section seams")
	var receipt: Array = a.voxels.serialise_edits()
	b.voxel_at(cave) # Materialise the generated base before replaying edits.
	check(b.voxels.load_edits(receipt) and b.voxel_at(cave) == 0, "same seed replays saved sparse cave edits")
	check(b.prepare_mesh_data(section).quads == after.quads, "regenerated mesh data deterministic after reload")
	check(a.voxels.estimated_bytes() < a.voxels.generated.size() * STORE.VOLUME, "empty and solid halo sections remain compact")
	print("EXPANSION VOXEL WORLD RESULT: %d failures" % failed)
	quit(0 if failed == 0 else 1)
