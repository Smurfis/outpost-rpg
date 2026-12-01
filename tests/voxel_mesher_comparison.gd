extends SceneTree
## Same padded 16^3 opaque-cube inputs, isolated synchronous mesh builds.
## Legacy IDs 1..7 are benchmark-local; do not use these in SQLite worlds.
const LEGACY = preload("res://scripts/world/voxel_section_mesher.gd")
const CITY = preload("res://scripts/world/city_lab_mesher.gd")
const PROFILE = preload("res://scripts/world/voxel_cave_profile.gd")
const CITY_PLAN = preload("res://scripts/world/voxel_native_city_plan.gd")
const CATALOG = preload("res://scripts/world/voxel_block_catalog.gd")
const PAD := 18
const SAMPLES := 7
const DIRECTIONS: Array[Vector3i] = [Vector3i.LEFT, Vector3i.RIGHT, Vector3i.DOWN, Vector3i.UP, Vector3i.FORWARD, Vector3i.BACK]
var failures := 0

func _initialize() -> void:
	call_deferred("_run")

func _check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		push_error("VOXEL MESHER BENCHMARK TEST FAILED: " + message)

func _index(p: Vector3i) -> int:
	return (p.y + 1) * PAD * PAD + (p.z + 1) * PAD + p.x + 1

func _fixture(name: String) -> PackedByteArray:
	var data := PackedByteArray()
	data.resize(PAD * PAD * PAD)
	for y in range(-1, 17):
		for z in range(-1, 17):
			for x in range(-1, 17):
				var id := 0
				match name:
					"solid":
						if x >= 0 and x < 16 and y >= 0 and y < 16 and z >= 0 and z < 16:
							id = 1
					"buried":
						id = 1
					"terrain":
						var height := 4 + floori(2.0 * sin(float(x) * 0.37) + 2.0 * cos(float(z) * 0.29))
						if y <= height:
							id = 2 if y == height else 1
					"cave":
						# A roof, floor, winding cavity and an intersecting shaft,
						# including occupied neighboring chunk cells.
						var center := 7 + floori(2.0 * sin(float(z) * 0.4))
						if not (abs(x - center) <= 2 and y >= 4 and y <= 8) and not (abs(x - 7) <= 1 and abs(z - 5) <= 1 and y >= 4):
							id = 1
					"city":
						if y <= 1:
							id = 3
						elif y >= 12:
							id = 4
						elif y <= 7 and (posmod(x, 8) == 0 or posmod(z, 8) == 0) and not (y <= 4 and (posmod(x, 8) == 4 or posmod(z, 8) == 4)):
							id = 5
						elif y == 2 and posmod(x, 4) == 0 and posmod(z, 4) == 0:
							id = 6
					"checker":
						if posmod(x + y + z, 2) == 0:
							id = 1 + posmod(x + z, 7)
					"sparse_seam":
						# Crosses the padded +X boundary and includes both open
						# rectangles and corners with nonuniform occlusion.
						if y == 5 and x >= 8 and z >= 6 and z <= 9:
							id = 1 if z < 8 else 2
						if y == 6 and z == 6 and x >= 14:
							id = 3
						if Vector3i(x,y,z) == Vector3i(3,12,2):
							id = 2
				data[_index(Vector3i(x, y, z))] = id
	return data

# Preserve occupancy and equality of original IDs by a per-fixture bijection.
# Legacy palette supports seven cube IDs. Never flatten ramps or conflate
# two original materials just to make a sample fit the comparison.
func _generated_buffer(profile: PROFILE, plan: CITY_PLAN, origin: Vector3i) -> PackedByteArray:
	var buffer = ClassDB.instantiate("VoxelBuffer")
	buffer.create(PAD, PAD, PAD)
	var padded_origin := origin - Vector3i.ONE
	profile.fill_block(buffer, padded_origin)
	if plan != null:
		plan.fill_block(buffer, padded_origin)
	var mapping := {0:0}
	var data := PackedByteArray()
	data.resize(PAD * PAD * PAD)
	for y in range(-1, 17):
		for z in range(-1, 17):
			for x in range(-1, 17):
				var id := int(buffer.get_voxel(x + 1, y + 1, z + 1, 0))
				if id != 0 and CATALOG.shape(id) != "cube":
					return PackedByteArray()
				if not mapping.has(id):
					if mapping.size() >= 8:
						return PackedByteArray()
					mapping[id] = mapping.size()
				data[_index(Vector3i(x,y,z))] = mapping[id]
	if _expected_planes(data).is_empty():
		return PackedByteArray()
	print("MESHER GENERATED origin=", origin, " original_to_fixture_id=", mapping)
	return data

func _expected_planes(data: PackedByteArray) -> Dictionary:
	var result := {}
	for y in range(16):
		for z in range(16):
			for x in range(16):
				var p := Vector3i(x, y, z)
				if data[_index(p)] == 0:
					continue
				for n in DIRECTIONS:
					if data[_index(p + n)] != 0:
						continue
					var axis := 0 if n.x != 0 else 1 if n.y != 0 else 2
					var plane := p[axis] + maxi(0, n[axis])
					var key := Vector3i(axis, n[axis], plane)
					result[key] = int(result.get(key, 0)) + 1
	return result

# Twice the triangle area per oriented integer plane. This independently
# catches missing/extra area, wrong winding and out-of-chunk geometry.
# It is not a proof of identical per-cell coverage or material/UV/AO parity.
func _mesh_planes(mesh: Mesh, name: String) -> Dictionary:
	var result := {}
	if mesh == null:
		return result
	var faces := mesh.get_faces()
	for i in range(0, faces.size(), 3):
		var a := faces[i]
		var b := faces[i + 1]
		var c := faces[i + 2]
		var cross := (c - a).cross(b - a)
		var axis := 0 if absf(cross.x) > 0.001 else 1 if absf(cross.y) > 0.001 else 2
		var area2 := absf(cross[axis])
		if area2 <= 0.001 or absf(cross[(axis + 1) % 3]) > 0.001 or absf(cross[(axis + 2) % 3]) > 0.001:
			_check(false, name + " non-axis-aligned or degenerate triangle")
			return {}
		for p in [a, b, c]:
			if not AABB(Vector3(-0.001, -0.001, -0.001), Vector3(16.002, 16.002, 16.002)).has_point(p):
				_check(false, name + " triangle outside center chunk")
				return {}
		var plane := roundi(a[axis])
		if absf(a[axis] - plane) > 0.001 or absf(area2 - roundi(area2)) > 0.001:
			_check(false, name + " unexpected nonintegral cube geometry")
			return {}
		var key := Vector3i(axis, 1 if cross[axis] > 0 else -1, plane)
		result[key] = int(result.get(key, 0)) + roundi(area2)
	return result

# Clip each projected triangle against each intersected unit square.
# The per-cell area oracle catches misplaced faces that cancel on one plane.
# It deliberately does not claim material, UV or AO parity.
func _clip_axis(poly: PackedVector2Array, axis: int, edge: float, keep_high: bool) -> PackedVector2Array:
	var result := PackedVector2Array()
	if poly.is_empty():
		return result
	var a := poly[poly.size() - 1]
	var a_inside := a[axis] >= edge if keep_high else a[axis] <= edge
	for b in poly:
		var b_inside := b[axis] >= edge if keep_high else b[axis] <= edge
		if a_inside != b_inside:
			var t := (edge - a[axis]) / (b[axis] - a[axis])
			result.append(a.lerp(b, t))
		if b_inside:
			result.append(b)
		a = b
		a_inside = b_inside
	return result

func _twice_area(poly: PackedVector2Array) -> float:
	var area := 0.0
	for i in range(poly.size()):
		area += poly[i].cross(poly[(i + 1) % poly.size()])
	return absf(area)

func _expected_cells(data: PackedByteArray) -> Dictionary:
	var result := {}
	for y in range(16):
		for z in range(16):
			for x in range(16):
				var p := Vector3i(x,y,z)
				if data[_index(p)] == 0:
					continue
				for n in DIRECTIONS:
					if data[_index(p + n)] == 0:
						result[[p,n]] = 2.0
	return result

func _check_cell_coverage(mesh: Mesh, data: PackedByteArray, name: String) -> void:
	var expected := _expected_cells(data)
	var actual := {}
	if mesh != null:
		var faces := mesh.get_faces()
		for i in range(0, faces.size(), 3):
			var a := faces[i]
			var b := faces[i + 1]
			var c := faces[i + 2]
			var cross := (c - a).cross(b - a)
			var axis := 0 if absf(cross.x) > 0.001 else 1 if absf(cross.y) > 0.001 else 2
			var u := (axis + 1) % 3
			var v := (axis + 2) % 3
			var n := Vector3i.ZERO
			n[axis] = 1 if cross[axis] > 0.0 else -1
			var plane := roundi(a[axis])
			var triangle := PackedVector2Array([Vector2(a[u],a[v]),Vector2(b[u],b[v]),Vector2(c[u],c[v])])
			for j in range(floori(minf(a[v],minf(b[v],c[v]))), ceili(maxf(a[v],maxf(b[v],c[v])))):
				for k in range(floori(minf(a[u],minf(b[u],c[u]))), ceili(maxf(a[u],maxf(b[u],c[u])))):
					var poly := _clip_axis(triangle,0,float(k),true)
					poly = _clip_axis(poly,0,float(k+1),false)
					poly = _clip_axis(poly,1,float(j),true)
					poly = _clip_axis(poly,1,float(j+1),false)
					var area := _twice_area(poly)
					if area <= 0.00001:
						continue
					var p := Vector3i.ZERO
					p[axis] = plane - maxi(0,n[axis])
					p[u] = k
					p[v] = j
					var key := [p,n]
					actual[key] = float(actual.get(key,0.0)) + area
	_check(actual.size() == expected.size(), name + " unit face count mismatch")
	for key in expected:
		if absf(float(actual.get(key,0.0)) - 2.0) > 0.001:
			_check(false, name + " missing or duplicated unit face " + str(key))
			return

func _stats(mesh: Mesh) -> Dictionary:
	var vertices := 0
	var triangles := 0
	if mesh != null:
		for surface in range(mesh.get_surface_count()):
			var arrays := mesh.surface_get_arrays(surface)
			var count: int = arrays[Mesh.ARRAY_VERTEX].size()
			vertices += count
			var indices = arrays[Mesh.ARRAY_INDEX]
			triangles += floori(float(indices.size() if indices != null and not indices.is_empty() else count) / 3.0)
	return {"vertices":vertices, "triangles":triangles, "surfaces":0 if mesh == null else mesh.get_surface_count()}

# Sample interpolated vertex color inside each oriented unit face. The
# material resource is part of the key, so batching faces into a wrong
# surface fails even if the vertex colors and triangle coverage agree.
func _appearance(mesh: Mesh) -> Dictionary:
	var result := {}
	for surface in range(mesh.get_surface_count()):
		var material := mesh.surface_get_material(surface)
		var arrays := mesh.surface_get_arrays(surface)
		var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var colors: PackedColorArray = arrays[Mesh.ARRAY_COLOR]
		var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
		for i in range(0,indices.size(),3):
			var a := vertices[indices[i]]
			var b := vertices[indices[i+1]]
			var c := vertices[indices[i+2]]
			var cross := (b-a).cross(c-a)
			var axis := cross.abs().max_axis_index()
			var u := (axis+1)%3
			var v := (axis+2)%3
			var edge_b := Vector2(b[u]-a[u],b[v]-a[v])
			var edge_c := Vector2(c[u]-a[u],c[v]-a[v])
			var det := edge_b.cross(edge_c)
			for x in range(floori(minf(a[u],minf(b[u],c[u]))),ceili(maxf(a[u],maxf(b[u],c[u])))):
				for y in range(floori(minf(a[v],minf(b[v],c[v]))),ceili(maxf(a[v],maxf(b[v],c[v])))):
					for offset: Vector2 in [Vector2(0.21,0.37), Vector2(0.79,0.63)]:
						var relative := Vector2(x-a[u],y-a[v])+offset
						var wb := relative.cross(edge_c)/det
						var wc := edge_b.cross(relative)/det
						if minf(wb,wc)<-0.00001 or wb+wc>1.00001:
							continue
						var key := [axis,signi(roundi(cross[axis])),roundi(a[axis]),x,y,offset,material]
						result[key] = colors[indices[i]]*(1-wb-wc)+colors[indices[i+1]]*wb+colors[indices[i+2]]*wc
	return result

func _check_appearance(stock, buffer, materials: Array[Material], expected_faces: int, fork_available: bool) -> void:
	for ao in [false,true]:
		stock.occlusion_enabled = ao
		var reference := _appearance(stock.build_mesh(buffer,materials))
		_check(reference.size()==expected_faces*2,"Sparse stock shading coverage incomplete")
		if not fork_available:
			continue
		stock.call("set_outpost_untextured_greedy",true)
		var candidate := _appearance(stock.build_mesh(buffer,materials))
		stock.call("set_outpost_untextured_greedy",false)
		_check(candidate.size()==reference.size(),"Fork shading coverage differs")
		for key in reference:
			var color: Color = reference[key]
			if not candidate.has(key) or not color.is_equal_approx(candidate[key]):
				_check(false,"Fork material or interpolated color mismatch, AO=%s, sample=%s" % [ao,key])
				break

func _benchmark(name: String, build: Callable, expected: Dictionary, data: PackedByteArray) -> Dictionary:
	for i in range(2):
		build.call()
	var times: Array[int] = []
	var mesh: Mesh
	for i in range(SAMPLES):
		var started := Time.get_ticks_usec()
		mesh = build.call() as Mesh
		times.append(Time.get_ticks_usec() - started)
	times.sort()
	var expected_area := {}
	for key in expected:
		expected_area[key] = expected[key] * 2
	_check(_mesh_planes(mesh, name) == expected_area, name + " oriented surface area mismatch")
	_check_cell_coverage(mesh, data, name)
	var stats := _stats(mesh)
	stats["median_usec"] = times[SAMPLES >> 1]
	stats["max_usec"] = times.back()
	return stats

func _legacy_native_mesh(legacy: LEGACY, data: PackedByteArray, packed: bool) -> Mesh:
	var result := legacy._native_packed(data, "") if packed else legacy._selected_greedy(data)
	if result.is_empty() or not bool(result.get("native_greedy", false)):
		_check(false, "Unexpected native fallback")
		return null
	return legacy.publish_mesh(result)

func _run() -> void:
	for class_id in ["VoxelBuffer", "VoxelMesherBlocky", "VoxelBlockyLibrary", "VoxelBlockyModelEmpty", "VoxelBlockyModelCube"]:
		if not ClassDB.class_exists(class_id):
			_check(false, "Missing native class " + class_id)
			quit(1)
			return
	var library = ClassDB.instantiate("VoxelBlockyLibrary")
	library.add_model(ClassDB.instantiate("VoxelBlockyModelEmpty"))
	var material := StandardMaterial3D.new()
	material.vertex_color_use_as_albedo = true
	var colors := CITY.new()
	for id in range(1, 8):
		var model = ClassDB.instantiate("VoxelBlockyModelCube")
		model.color = colors.palette[id - 1]
		model.set_material_override(0, material)
		model.set_mesh_collision_enabled(0, true)
		library.add_model(model)
	library.bake()
	var stock = ClassDB.instantiate("VoxelMesherBlocky")
	stock.library = library
	if stock.get_minimum_padding() != 1 or stock.get_maximum_padding() != 1:
		_check(false, "Unexpected native padding")
		quit(1)
		return
	var fork_available: bool = stock.has_method("set_outpost_untextured_greedy")
	if OS.get_environment("OUTPOST_REQUIRE_FORK_GREEDY") == "1" and not fork_available:
		_check(false, "Required custom Voxel Tools mesher unavailable")
		quit(1)
		return
	var materials: Array[Material] = [material]
	var legacy := LEGACY.new()
	var native_available := legacy.configure_native(true)
	if OS.get_environment("OUTPOST_REQUIRE_CPP_COMPARISON") == "1" and not native_available:
		_check(false, "Required legacy C++ extension is unavailable")
		quit(1)
		return
	print("MESHER BENCHMARK legacy_cpp_available=", native_available)
	var fixtures := {}
	for name in ["empty", "solid", "buried", "terrain", "cave", "city", "checker", "sparse_seam"]:
		fixtures[name] = _fixture(name)
	var profile := PROFILE.new()
	var plan := CITY_PLAN.new()
	if not plan.build(profile):
		_check(false, "Generated city plan failed")
		quit(1)
		return
	var surface_origin := Vector3i(0, int(profile.column(8,8).x) - 8, 0)
	var surface := _generated_buffer(profile, null, surface_origin)
	_check(not surface.is_empty(), "No comparable generated surface")
	if not surface.is_empty():
		fixtures["generated_surface"] = surface
	for origin in [Vector3i(24,-24,8), Vector3i(16,-32,0), Vector3i(-16,-32,-16), Vector3i(21,-8,5)]:
		var data := _generated_buffer(profile, null, origin)
		if not data.is_empty():
			fixtures["generated_cave"] = data
			break
	_check(fixtures.has("generated_cave"), "No comparable generated cave")
	for origin in [Vector3i(80,-40,0), Vector3i(96,-40,0), Vector3i(112,-40,0), Vector3i(80,-40,-24), Vector3i(96,-40,-24), Vector3i(112,-40,16)]:
		var data := _generated_buffer(profile, plan, origin)
		if not data.is_empty():
			fixtures["generated_city"] = data
			break
	_check(fixtures.has("generated_city"), "No comparable generated city")
	for key in fixtures:
		var name := str(key)
		var data: PackedByteArray = fixtures[key]
		var buffer = ClassDB.instantiate("VoxelBuffer")
		buffer.create(PAD, PAD, PAD)
		# Excluded from all timings: same immutable inputs are reused.
		for y in range(-1, 17):
			for z in range(-1, 17):
				for x in range(-1, 17):
					buffer.set_voxel(int(data[_index(Vector3i(x, y, z))]), x + 1, y + 1, z + 1, 0)
		var expected := _expected_planes(data)
		if name=="sparse_seam":
			# Use a separate library so historical timed cases keep their
			# original single-material configuration.
			var second: Material = material.duplicate()
			var split = ClassDB.instantiate("VoxelBlockyLibrary")
			split.add_model(ClassDB.instantiate("VoxelBlockyModelEmpty"))
			for id in range(1,4):
				var block = ClassDB.instantiate("VoxelBlockyModelCube")
				block.color = colors.palette[id-1]
				block.set_material_override(0,second if id==2 else material)
				split.add_model(block)
			split.bake()
			stock.library = split
			var split_materials: Array[Material] = [material,second]
			_check_appearance(stock,buffer,split_materials,_expected_cells(data).size(),fork_available)
			stock.library = library
		var legacy_result := _benchmark(name + "/legacy_gd", func(): return legacy.publish_mesh(legacy._greedy(data)), expected, data)
		stock.occlusion_enabled = false
		var stock_plain := _benchmark(name + "/stock_no_ao", func(): return stock.build_mesh(buffer, materials), expected, data)
		stock.occlusion_enabled = true
		var stock_ao := _benchmark(name + "/stock_ao", func(): return stock.build_mesh(buffer, materials), expected, data)
		var row := {"case":name, "legacy_gd":legacy_result, "stock_no_ao":stock_plain, "stock_ao":stock_ao}
		if fork_available:
			stock.call("set_outpost_untextured_greedy",true)
			_check(bool(stock.call("get_outpost_untextured_greedy")), "Fork mesher rejected opt-in")
			var fork_ao := _benchmark(name + "/fork_greedy_ao", func(): return stock.build_mesh(buffer, materials), expected, data)
			stock.occlusion_enabled = false
			var fork_plain := _benchmark(name + "/fork_greedy_no_ao", func(): return stock.build_mesh(buffer, materials), expected, data)
			stock.call("set_outpost_untextured_greedy",false)
			stock.occlusion_enabled = true
			_check(fork_ao.triangles <= stock_ao.triangles and fork_plain.triangles <= stock_plain.triangles, name + " fork emitted more triangles")
			if name == "solid":
				_check(fork_plain.triangles == 12 and fork_ao.triangles == 12, "Fork did not merge solid cube faces")
			row["fork_greedy_ao"] = fork_ao
			row["fork_greedy_no_ao"] = fork_plain
		if native_available:
			var packed := legacy._native_packed(data, "")
			# Never label a silent GDScript fallback as C++.
			if not packed.is_empty():
				row["legacy_cpp_packed"] = _benchmark(name + "/legacy_cpp_packed", func(): return _legacy_native_mesh(legacy, data, true), expected, data)
			else:
				_check(OS.get_environment("OUTPOST_REQUIRE_CPP_COMPARISON") != "1", name + " packed C++ path unavailable")
				row["legacy_cpp_quads"] = _benchmark(name + "/legacy_cpp_quads", func(): return _legacy_native_mesh(legacy, data, false), expected, data)
		if name == "solid":
			_check(legacy_result.triangles == 12, "solid legacy must merge to six quads")
		if name == "empty" or name == "buried":
			_check(legacy_result.triangles == 0 and stock_ao.triangles == 0 and stock_plain.triangles == 0, "empty or fully buried input produced faces")
		print("MESHER BENCHMARK ", JSON.stringify(row))
	if failures == 0:
		print("VOXEL MESHER BENCHMARK TEST PASS")
	quit(0 if failures == 0 else 1)
