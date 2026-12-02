extends RefCounted
## Pure, deterministic natural population for 16x16 world columns. Every
## 4x4 cell owns at most one candidate; adjacent chunks cannot duplicate it.
## No rendering, global randomness, gameplay nodes or save side effects.
const DATA = preload("res://scripts/world/expansion_terrain_data.gd")
const STEP := 4
const FOREST_SPECIES := [0,0,0,1,2,3,4]

static func plan(source: DATA,cx: int,cz: int) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for dz in range(2,16,STEP):
		for dx in range(2,16,STEP):
			var x := cx*16+dx
			var z := cz*16+dz
			if source.camp_overlaps(x,z,2): continue
			var sample: Dictionary = source.column(x,z)
			var h := int(sample.height)
			if h <= DATA.SEA+1: continue
			var biome := str(sample.biome)
			var digest := ("%d:natural-v2:%d:%d" % [source.geography.world_seed,x,z]).sha256_buffer()
			var roll := float(digest[0])/255.0
			var cluster := source.geography.field(x,z,56,"woodland_clusters")
			var kind := ""
			var species := -1
			var size := 1.0
			match biome:
				"dense_forest","forest":
					var tree_density := clampf(float(sample.canopy)*(0.55+cluster*0.75),0.0,0.88)
					if roll < tree_density:
						kind = "wood"
					elif roll < minf(0.96,tree_density+0.22):
						kind = ["fiber","berries","mushrooms","herbs"][int(digest[1])%4]
					elif roll < 0.98: kind = "stone"
				"grassland":
					if roll < 0.10+cluster*cluster*0.28: kind = "wood"
					elif roll < 0.53: kind = ["fiber","berries","herbs"][int(digest[1])%3]
					elif roll < 0.62: kind = "stone"
				"mountains","snowy_highlands","tundra":
					if roll < 0.12 and biome != "snowy_highlands": kind = "wood"
					elif roll < 0.49: kind = ["stone","stone","iron","coal"][int(digest[1])%4]
					elif roll < 0.59: kind = "herbs"
				"desert":
					if roll < 0.23: kind = ["stone","clay","iron"][int(digest[1])%3]
					elif roll < 0.31: kind = "fiber"
				"coast":
					if roll < 0.16: kind = ["stone","clay","reeds"][int(digest[1])%3]
			if kind.is_empty(): continue
			if kind == "wood":
				species = 3 if biome in ["mountains","tundra","snowy_highlands"] else FOREST_SPECIES[int(digest[2])%FOREST_SPECIES.size()]
				size = lerpf(1.15,1.85,float(digest[3])/255.0)
			elif kind in ["stone","iron","coal","clay"]:
				size = lerpf(0.75,1.35,float(digest[3])/255.0)
			else:
				size = lerpf(0.70,1.10,float(digest[3])/255.0)
			result.append({"id":"natural:%d:%d" % [x,z],"position":Vector3(x+0.5,h,z+0.5),"kind":kind,"species":species,"size":size})
	return result
