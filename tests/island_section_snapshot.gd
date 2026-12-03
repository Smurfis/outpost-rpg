extends SceneTree
const ISLAND = preload("res://scripts/world/fractal_archipelago_data.gd")
const WORLD = preload("res://scripts/world/expansion_voxel_world.gd")
const STORE = preload("res://scripts/world/voxel_section_store.gd")
const MESHER = preload("res://scripts/world/voxel_section_mesher.gd")
const NATIVE = preload("res://scripts/world/native_section_collision.gd")

func _initialize() -> void:
	var source := ISLAND.new(64013, true)
	var store := STORE.new()
	for section: Vector3i in [Vector3i(10,-1,3), Vector3i(11,-1,3), Vector3i(10,0,3), Vector3i(11,0,3), Vector3i(-13,0,-4)]:
		var snapshot := WORLD.prepare_island_snapshot(source, section.x, section.y, section.z)
		if snapshot.has("uniform"): store.set_generated_uniform(section, snapshot.uniform)
		else: store.set_generated_dense(section, snapshot.data)
		for y in STORE.SIZE:
			for z in STORE.SIZE:
				for x in STORE.SIZE:
					var p := section * STORE.SIZE + Vector3i(x,y,z)
					if (store.voxel_at(p) != STORE.AIR) != source.is_solid(p.x,p.y,p.z):
						push_error("ISLAND SNAPSHOT FAIL: occupancy mismatch at " + str(p))
						quit(1)
						return
					if snapshot.island_top_tiles[z * STORE.SIZE+x] != source.top_tile(p.x,p.z):
						push_error("ISLAND SNAPSHOT FAIL: original surface tile mismatch")
						quit(1)
						return
	var block := Vector3i(175,0,63)
	var previous := store.voxel_at(block)
	if previous == STORE.AIR:
		push_error("ISLAND SNAPSHOT FAIL: selected edit is not solid")
		quit(1)
		return
	var section := STORE.section_of(block)
	var mesher := MESHER.new()
	var before := mesher.build_data(store,section)
	if OS.get_environment("OUTPOST_REQUIRE_NATIVE_COLLISION") == "1":
		var native := NATIVE.new()
		var padded := mesher._padded(store,section.x,section.y,section.z)
		if native.build_collision(padded,before.quads) == null:
			push_error("ISLAND SNAPSHOT FAIL: native collision differs from section faces")
			quit(1)
			return
	store.set_edit(block,STORE.AIR)
	var after := mesher.build_data(store,section)
	if OS.get_environment("OUTPOST_REQUIRE_NATIVE_COLLISION") == "1":
		var native := NATIVE.new()
		var padded := mesher._padded(store,section.x,section.y,section.z)
		if native.build_collision(padded,after.quads) == null:
			push_error("ISLAND SNAPSHOT FAIL: native collision differs after excavation")
			quit(1)
			return
	var restored := STORE.new()
	var snapshot := WORLD.prepare_island_snapshot(source,section.x,section.y,section.z)
	if snapshot.has("uniform"): restored.set_generated_uniform(section,snapshot.uniform)
	else: restored.set_generated_dense(section,snapshot.data)
	if before.quads == after.quads or not restored.load_edits(store.serialise_edits()) or restored.voxel_at(block) != STORE.AIR:
		push_error("ISLAND SNAPSHOT FAIL: edit, remesh or persistence")
		quit(1)
		return
	store.set_edit(block,previous)
	if not store.serialise_edits().is_empty() or mesher.build_data(store,section).quads != before.quads:
		push_error("ISLAND SNAPSHOT FAIL: restored material did not remerge")
		quit(1)
		return
	print("ISLAND SNAPSHOT PASS")
	quit(0)
