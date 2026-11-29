extends SceneTree
const Data = preload("res://scripts/world/expansion_terrain_data.gd")
const Builder = preload("res://scripts/world/expansion_chunk_mesh.gd")
const Mesher = preload("res://scripts/world/city_lab_mesher.gd")
const World = preload("res://scripts/world/expansion_world_preview.gd")
const Atlas = preload("res://scripts/world/expansion_atlas.gd")
const Dwarven = preload("res://scripts/world/expansion_dwarven_preview.gd")
var failures := 0

func check(ok: bool,message: String) -> void:
	if not ok:
		failures += 1
		push_error(message)

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var data := Data.new(64012)
	check(data.chunk_at(-1,-17)==[-1,-2],"negative chunk addressing")
	check(data.chunk_at(1000000000000,-1000000000000)==[62500000000,-62500000000],"far chunk addressing")
	var a := data.column(-1,16)
	var b := Data.new(64012).column(-1,16)
	check(a==b,"column determinism")
	check(data.tree_at(-1,16,a)==data.tree_at(-1,16,b),"tree determinism")
	var site := data.site_at(-500,1000000000000)
	check(site==data.site_at(site["x"],site["z"]),"site identity changes within cell")
	var mesh := Builder.new().build(data,62500000000,-62500000000)
	check(mesh!=null and mesh.get_surface_count()==1,"far chunk mesh missing")
	if mesh!=null:
		var bounds := mesh.get_aabb()
		check(bounds.position.x>=-2.0 and bounds.end.x<=18.0 and bounds.position.z>=-2.0 and bounds.end.z<=18.0,"mesh vertices not local")
	var mesher := Mesher.new()
	var baseline := mesher.palette.duplicate()
	mesher.set_architecture("sandstone")
	check(mesher.palette!=baseline,"regional palette not applied")
	mesher.set_architecture("temperate")
	check(mesher.palette==baseline,"base city palette changed")
	check(data.side_color({"biome":"desert","temperature":0.8,"moisture":0.1}) != data.side_color({"biome":"forest","temperature":0.5,"moisture":0.7}),"Biome cliff palettes identical")
	var world := World.new()
	root.add_child(world)
	world.set_process(false)
	for i in range(60): world._load_one()
	check(world.chunks.size()==(2*world.radius+1)*(2*world.radius+1),"active chunk budget")
	world._jump(1000000000000,-1000000000000)
	check(world.chunks.is_empty(),"jump retained stale render coordinates")
	world._load_one()
	check(world.chunks.size()==1,"jump did not load destination chunk")
	for entry in world.chunks.values():
		var node: MeshInstance3D = entry["node"]
		check(absf(node.position.x)<=16.0 and absf(node.position.z)<=16.0,"far render position not local")
	world.local_position = Vector2(70.25,-5.5)
	var wx := world.world_x()
	var wz := world.world_z()
	world._rebase()
	check(wx==world.world_x() and wz==world.world_z(),"origin shift changed global position")
	check(absf(world.local_position.x)<64.0 and absf(world.local_position.y)<64.0,"origin shift failed")
	world._open_atlas()
	await process_frame
	var atlas_found := false
	for child in world.get_children():
		if child is Atlas:
			atlas_found = child.picture.texture != null
	check(atlas_found,"atlas did not produce its map texture")
	world.queue_free()
	await process_frame
	var dwarven := Dwarven.new()
	root.add_child(dwarven)
	dwarven.set_process(false)
	check(dwarven.city_linked,"dwarven preview did not connect its WFC city")
	for i in range(dwarven.descent_length,dwarven.route.size()):
		var delta: Vector3i = dwarven.route[i]-dwarven.route[i-1]
		check(absi(delta.x)+absi(delta.z)==1 and absi(delta.y)<=1,"dwarven street connection has a gap or steep step")
	dwarven.queue_free()
	await process_frame
	print("EXPANSION PREVIEW RESULT: %d failures" % failures)
	quit(0 if failures==0 else 1)
