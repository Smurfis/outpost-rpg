extends RefCounted
## Continuous macro geography; only bounded lattice remainders become floats.
const VERSION := 1
const LIMIT := 1000000000000000
const CONTINENT_SCALE := 8192
const CACHE_LIMIT := 8192
var world_seed: int
var _cache: Dictionary = {}

func _init(seed_value: int = 64012) -> void:
	world_seed = seed_value

@warning_ignore("integer_division")
func cell_at(value: int, scale: int) -> int:
	assert(scale > 0)
	var q: int = value / scale
	return q - 1 if value < 0 and posmod(value,scale) != 0 else q

func _corner(x: int, z: int, channel: String) -> float:
	var key := "%s:%d:%d" % [channel,x,z]
	if _cache.has(key):
		return float(_cache[key])
	var digest := ("%d:geography:v%d:%s" % [world_seed,VERSION,key]).sha256_buffer()
	var bits: int = int(digest[0]) | (int(digest[1]) << 8) | (int(digest[2]) << 16)
	var value := float(bits)/16777215.0
	if _cache.size() >= CACHE_LIMIT:
		_cache.clear()
	_cache[key] = value
	return value

func field(x: int, z: int, scale: int, channel: String) -> float:
	assert(abs(x) <= LIMIT and abs(z) <= LIMIT)
	var cx := cell_at(x,scale)
	var cz := cell_at(z,scale)
	var u := float(posmod(x,scale))/float(scale)
	var v := float(posmod(z,scale))/float(scale)
	u = u*u*(3.0-2.0*u)
	v = v*v*(3.0-2.0*v)
	return lerpf(lerpf(_corner(cx,cz,channel),_corner(cx+1,cz,channel),u),lerpf(_corner(cx,cz+1,channel),_corner(cx+1,cz+1,channel),u),v)

func sample(x: int, z: int) -> Dictionary:
	var land := 0.64*field(x,z,CONTINENT_SCALE,"continental")+0.26*field(x,z,2048,"shelf")+0.10*field(x,z,384,"coast")
	var temperature := 0.72*field(x,z,3072,"temperature")+0.28*field(x,z,768,"temperature_local")
	var moisture := 0.74*field(x,z,2048,"moisture")+0.26*field(x,z,512,"moisture_local")
	var relief := field(x,z,1024,"mountains")
	var ridge := 1.0-absf(2.0*field(x,z,192,"ridges")-1.0)
	var height := -7
	var biome := "ocean"
	var architecture := "none"
	var canopy := 0.0
	var dunes := 0.0
	if land >= 0.48:
		var inland := smoothstep(0.48,0.72,land)
		var highland := smoothstep(0.49,0.85,relief)*inland
		height = roundi(-2.0+inland*18.0+highland*(28.0+ridge*64.0))
		var effective_temperature := temperature-maxf(float(height)-18.0,0.0)*0.004
		if land < 0.505:
			biome = "coast"
			architecture = "coastal"
		elif effective_temperature < 0.30:
			biome = "snowy_highlands" if height >= 22 else "tundra"
			architecture = "dwarven" if height >= 30 else "northern"
			canopy = 0.15
		elif temperature > 0.57 and moisture < 0.43:
			biome = "desert"
			architecture = "sandstone"
			dunes = (1.0-moisture)*inland
			height += roundi(dunes*field(x,z,96,"dune_relief")*10.0)
		elif height >= 43:
			biome = "mountains"
			architecture = "dwarven"
			canopy = 0.12
		elif moisture > 0.60:
			biome = "dense_forest"
			architecture = "woodland"
			canopy = 0.85
		elif moisture > 0.49:
			biome = "forest"
			architecture = "woodland"
			canopy = 0.55
		else:
			biome = "grassland"
			architecture = "temperate"
	return {"land_signal":land,"height":height,"biome":biome,"architecture":architecture,"temperature":temperature,"moisture":moisture,"canopy":canopy,"dunes":dunes,"ridge":ridge}

func cache_size() -> int:
	return _cache.size()
