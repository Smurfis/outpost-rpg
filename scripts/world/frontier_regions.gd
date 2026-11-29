extends RefCounted
## First large-world region sampler. World coordinates, deterministic macro
## climate and coastline, no persistent per-cell cache or prebuilt meshes.
## A finite safety envelope deliberately excludes private dungeon space.
const HALF := 1024
const CORE_HALF := 384
const REGIONS := [
	{"id":"elderwood","name":"Elderwood Reach","center":Vector2i(-650,20),"radius":220.0,"profile":"woodland"},
	{"id":"highlands","name":"Frostpeak Highlands","center":Vector2i(90,-650),"radius":228.0,"profile":"mountain"}
]
var warp: FastNoiseLite
var elevation: FastNoiseLite
var ridges: FastNoiseLite
var climate: FastNoiseLite

func _init(world_seed: int) -> void:
	warp=_noise(world_seed+481,0.008,3)
	elevation=_noise(world_seed+193,0.007,4)
	ridges=_noise(world_seed+721,0.013,3)
	ridges.fractal_type=FastNoiseLite.FRACTAL_RIDGED
	climate=_noise(world_seed+933,0.009,3)

func _noise(s: int,f: float,octaves: int) -> FastNoiseLite:
	var n:=FastNoiseLite.new()
	n.seed=s
	n.frequency=f
	n.noise_type=FastNoiseLite.TYPE_PERLIN
	n.fractal_type=FastNoiseLite.FRACTAL_FBM
	n.fractal_octaves=octaves
	return n

func in_band(x: float,z: float) -> bool:
	var extent:=maxf(absf(x),absf(z))
	return extent>=CORE_HALF and extent<HALF

func near_land(x: float,z: float,padding: float) -> bool:
	if maxf(absf(x),absf(z))>HALF+padding: return false
	for region in REGIONS:
		var c: Vector2i=region["center"]
		if Vector2(x-c.x,z-c.y).length()<=float(region["radius"])+30.0+padding: return true
	return false

func region_at(x: float,z: float) -> Dictionary:
	var best: Dictionary={}
	var distance:=INF
	for region in REGIONS:
		var c: Vector2i=region["center"]
		var d:=Vector2(x-c.x,z-c.y).length()-float(region["radius"])
		if d<distance:
			distance=d
			best=region
	return best

func margin_at(x: float,z: float) -> float:
	if not in_band(x,z) or not near_land(x,z,12.0): return -100000.0
	var wx:=warp.get_noise_2d(x+317.0,z-971.0)*18.0
	var wz:=warp.get_noise_2d(x-543.0,z+293.0)*18.0
	var best: float=-100000.0
	for region in REGIONS:
		var c: Vector2i=region["center"]
		best=maxf(best,float(region["radius"])-Vector2(x+wx-c.x,z+wz-c.y).length())
	return best

func height_at(x: int,z: int) -> int:
	var px:=x+0.5
	var pz:=z+0.5
	var m:=margin_at(px,pz)
	if m<=0.0: return -4-floori(-m/3.0) if m>-9.0 else -7
	var beach:= -3.0+floorf(m/2.4)
	if m<=12.0: return int(beach)
	var profile: String=region_at(px,pz)["profile"]
	var broad:=elevation.get_noise_2d(px,pz)
	var ridge: float=(ridges.get_noise_2d(px,pz)+1.0)*0.5
	var hill:=9.0+broad*8.0+ridge*7.0
	if profile=="mountain":
		hill=15.0+broad*10.0+ridge*24.0
	var inland:=lerpf(beach,hill,smoothstep(12.0,40.0,m))
	return clampi(roundi(inland),-3,44)

func biome_at(x: float,z: float) -> String:
	var m:=margin_at(x,z)
	if m<=0.0: return "kelp_coast" if m>-18.0 else "open_ocean"
	var h:=height_at(floori(x),floori(z))
	var moisture:=climate.get_noise_2d(x,z)
	if h>=27: return "alpine_ridge"
	if region_at(x,z)["profile"]=="mountain":
		return "pine_woodland" if h<22 and moisture> -0.12 else "rocky_highlands"
	return "elderwood" if moisture> -0.18 else "warm_meadow"

func dry_mask_at(x: int,z: int) -> bool:
	# Matches height_at: every cell past the first submerged terrace is dry.
	# Avoid height/noise-cache allocation when rasterizing the ocean mask.
	return margin_at(x+0.5,z+0.5)>=2.4

func resources_for_chunk(source,key: Vector2i,size: int) -> Array[Dictionary]:
	var result: Array[Dictionary]=[]
	# A global six-cell lattice with deterministic per-cell offsets. No
	# shared RNG state or generation-order-dependent tree addresses.
	for z in range(key.y+3,key.y+size,6):
		for x in range(key.x+3,key.x+size,6):
			var hash_value:=posmod(x*73856093+z*19349663+source.seed,2147483647)
			var p:=Vector2i(x+posmod(hash_value,3)-1,z+posmod(hash_value/3,3)-1)
			if margin_at(p.x+0.5,p.y+0.5)<7.0: continue
			var y:=height_at(p.x,p.y)
			if y<0: continue
			var flat:=true
			for d in [Vector2i.LEFT,Vector2i.RIGHT,Vector2i.UP,Vector2i.DOWN]:
				if absi(height_at(p.x+d.x,p.y+d.y)-y)>1: flat=false
			if not flat: continue
			var habitat:=biome_at(p.x+0.5,p.y+0.5)
			var roll:=posmod(hash_value/13,100)
			var kind: String=""
			match habitat:
				"elderwood","pine_woodland":
					kind="wood" if roll<68 else "fiber" if roll<82 else "herbs" if roll<90 else ""
				"warm_meadow":
					kind="wood" if roll<15 else "fiber" if roll<48 else "berries" if roll<65 else ""
				"rocky_highlands","alpine_ridge":
					kind="stone" if roll<42 else "coal" if roll<55 else "iron" if roll<63 else ""
			if kind.is_empty(): continue
			result.append({"kind":kind,"cell":p,"height":y,"habitat":habitat,"tier":2 if kind in ["coal","iron"] else 1})
	return result
