extends SceneTree
const Geography = preload("res://scripts/world/world_geography.gd")
var failures := 0

func check(condition: bool, message: String) -> void:
	if not condition:
		failures += 1
		push_error(message)

func _initialize() -> void:
	var a := Geography.new(64012)
	var b := Geography.new(64012)
	check(a.cell_at(-1,88) == -1 and a.cell_at(-88,88) == -1 and a.cell_at(-89,88) == -2,"negative lattice coordinates")
	var points: Array = [[0,0],[-1,0],[87,88],[88,88],[-88,-89],[1000000000000,-1000000000000],[1000000000001,-1000000000000]]
	var expected: Array = []
	for p in points:
		expected.append(a.sample(p[0],p[1]))
	for i in range(points.size()-1,-1,-1):
		var p: Array = points[i]
		check(b.sample(p[0],p[1]) == expected[i],"sampling order changed world")
	check(expected[5] != expected[6],"far positions aliased")
	check(a.sample(88,88) != Geography.new(64013).sample(88,88),"seed ignored")
	for x in [-2048,-1024,0,1024,2048,1000000000000]:
		check(absf(a.field(x-1,37,1024,"test")-a.field(x,37,1024,"test")) < 0.001,"x discontinuity")
		check(absf(a.field(37,x-1,1024,"test")-a.field(37,x,1024,"test")) < 0.001,"z discontinuity")
	var counts: Dictionary = {}
	var widest_land := 0
	var widest_ocean := 0
	var max_biomes := 0
	for z in range(-16384,16384,256):
		var land_run := 0
		var ocean_run := 0
		var inland_biomes: Dictionary = {}
		for x in range(-16384,16384,256):
			var data := a.sample(x,z)
			var biome: String = data["biome"]
			counts[biome] = int(counts.get(biome,0))+1
			if biome == "ocean":
				land_run = 0
				inland_biomes.clear()
				ocean_run += 256
				widest_ocean = maxi(widest_ocean,ocean_run)
			else:
				ocean_run = 0
				land_run += 256
				inland_biomes[biome] = true
				max_biomes = maxi(max_biomes,inland_biomes.size())
				widest_land = maxi(widest_land,land_run)
	check(counts.has("ocean") and counts.size() >= 5,"insufficient macro geography diversity")
	check(widest_land >= 2048 and widest_ocean >= 2048,"insufficient sampled land or ocean span")
	check(max_biomes >= 4,"insufficient multi-biome sampled land span")
	check(a.cache_size() <= Geography.CACHE_LIMIT,"cache unbounded")
	check(a.sample(0,0) == expected[0],"cache eviction changed world")
	print("WORLD GEOGRAPHY BIOMES: ",counts," | sampled land ",widest_land," ocean ",widest_ocean," biomes ",max_biomes)
	print("WORLD GEOGRAPHY RESULT: %d failures" % failures)
	quit(0 if failures == 0 else 1)
