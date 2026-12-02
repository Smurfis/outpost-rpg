extends RefCounted
## Oasis-inspired deterministic archipelago. Deliberately separate from the
## starter island so Outpost's existing terrain, camp and coastline stay intact.
const CAVES = preload("res://scripts/world/stepped_cave_tunnels.gd")
const PATHS=preload("res://scripts/world/intentional_island_paths.gd")
var planned_roads:Dictionary={}
var planned_routes:Dictionary={}
var road_regions:Dictionary={}
const SEA_LEVEL: float = -2.82
const BEDROCK: int = -7
const OCEAN_PLAY_HALF: int = 384
# Exploration islands lie across real swimmable water, beyond home +/-96.
var islands: Array[Dictionary] = [
	{"center": Vector2i(172, 62), "radius": 36.0, "strength": 0.7},
	{"center": Vector2i(-200, -58), "radius": 44.0, "strength": 1.15},
	{"center": Vector2i(18, 232), "radius": 46.0, "strength": 1.4},
]
var seed: int
var caves
var _fuzz: FastNoiseLite
var _fractal: FastNoiseLite
var _ridges: FastNoiseLite
var _height_cache: Dictionary = {}
var _margin_cache: Dictionary = {}

var expanded:bool=false

func _init(world_seed: int = 64012, expand:bool=false) -> void:
	seed = world_seed
	expanded=expand
	if expanded:
		# Extend the legacy ocean without moving the three original islands.
		# Keep generous separation and remain inside the legacy water mask.
		islands.append({"center":Vector2i(285,-205),"radius":42.0,"strength":1.25,"faction":"goblin"})
		islands.append({"center":Vector2i(-275,205),"radius":40.0,"strength":1.1,"faction":"goblin"})
		islands.append({"center":Vector2i(160,-285),"radius":31.0,"strength":0.8})

	_fuzz = FastNoiseLite.new()
	_fuzz.seed = seed + 17
	_fuzz.noise_type = FastNoiseLite.TYPE_PERLIN
	_fuzz.frequency = 0.035
	_fuzz.fractal_type = FastNoiseLite.FRACTAL_FBM
	_fuzz.fractal_octaves = 3
	_fractal = FastNoiseLite.new()
	_fractal.seed = seed + 113
	_fractal.noise_type = FastNoiseLite.TYPE_PERLIN
	_fractal.frequency = 0.032
	_fractal.fractal_type = FastNoiseLite.FRACTAL_FBM
	_fractal.fractal_octaves = 6 # Original Oasis detail layering
	_fractal.fractal_lacunarity = 3.0
	_fractal.fractal_gain = 0.4
	_ridges = FastNoiseLite.new()
	_ridges.seed = seed + 701
	_ridges.noise_type = FastNoiseLite.TYPE_PERLIN
	_ridges.frequency = 0.039
	_ridges.fractal_type = FastNoiseLite.FRACTAL_RIDGED
	_ridges.fractal_octaves = 4
	caves = CAVES.new()
	caves.configure(self)

func margin_at(x: float, z: float) -> float:
	var key := Vector2i(floori(x), floori(z))
	if _margin_cache.has(key):
		return float(_margin_cache[key])
	var warp_x: float = _fuzz.get_noise_2d(x + 331.0, z - 811.0) * 3.5
	var warp_z: float = _fuzz.get_noise_2d(x - 917.0, z + 177.0) * 3.5
	var best: float = -100000.0
	for island in islands:
		var center: Vector2i = island["center"]
		var delta := Vector2(x + warp_x - float(center.x), z + warp_z - float(center.y))
		var coast: float = float(island["radius"]) - delta.length()
		best = maxf(best, coast)
	_margin_cache[key] = best
	return best

func is_land_at(x: float, z: float) -> bool:
	return margin_at(x, z) > 0.0

func height_at(x: int, z: int) -> int:
	var key := Vector2i(x, z)
	if _height_cache.has(key):
		return int(_height_cache[key])
	var margin: float = margin_at(float(x) + 0.5, float(z) + 0.5)
	if margin <= 0.0:
		return BEDROCK
	var strength: float = 1.0
	for island in islands:
		var center: Vector2i = island["center"]
		if Vector2(x - center.x, z - center.y).length() < float(island["radius"]) + 5.0:
			strength = float(island["strength"])
			break
	# The continental mask rises out of the ocean, then fBm forms hills and
	# ridged noise grows rocky elevations progressively farther inland.
	var continent: float = minf(margin, 20.0) * 0.32
	var hills: float = _fractal.get_noise_2d(float(x), float(z)) * 3.0
	var ridge_sample: float = (_ridges.get_noise_2d(float(x), float(z)) + 1.0) * 0.5
	var ridge: float = ridge_sample * 12.0 * strength * smoothstep(7.0, 23.0, margin)
	# A swimmer's feet sit at sea level - 0.78. The previous minimum
	# coastal top was -2, creating a 1.6m wall at the first dry cell while
	# the player only auto-steps 1.05m. Start with a shallow submerged -3
	# landing tile, then ascend in regular one-block terraces.
	var raw_height: float = -2.0 + continent + hills + ridge
	var coastal_steps: float = floorf(maxf(margin, 0.0) / 2.4)
	var accessible_shore: float = -3.0 + coastal_steps
	var blend: float = smoothstep(11.0, 25.0, margin)
	var height: int = roundi(lerpf(accessible_shore, raw_height, blend))
	# A broad eastward access route guarantees a traversable walk from
	# the ocean to each island's small cave entrance and its inland slopes.
	# Pure coastline terraces remain in this corridor; no random ridge
	# can insert a two-block wall in the landing approach.
	for island in islands:
		var center: Vector2i = island["center"]
		var dx: float = float(x) + 0.5 - float(center.x)
		var dz: float = float(z) + 0.5 - float(center.y)
		if dx >= -3.0 and absf(dz) <= 2.5 and dx <= float(island["radius"]) + 5.0:
			height = roundi(accessible_shore)
			break
	_height_cache[key] = height
	return height

func is_solid(x: int, y: int, z: int) -> bool:
	if y < BEDROCK:
		return false
	var cave_floor: int = caves.floor_at(x, z)
	if cave_floor != CAVES.INVALID_FLOOR:
		# Support even a rare low spot along the tunnel: never allow
		# Perlin valleys to remove the stairs beneath the player's feet.
		if y < cave_floor:
			return true
		if y < caves.ceiling_at(x, z, cave_floor):
			return false
	return y < height_at(x, z)

# Column form of is_solid for the two meshers. Foundations reach the cave
# floor even when the local surface is lower. Bits start at BEDROCK.
func solid_column(x: int, z: int) -> int:
	var floor_y: int = caves.floor_at(x,z)
	var top := maxi(height_at(x,z),floor_y)
	assert(top-BEDROCK < 63)
	var solid := (1 << (top-BEDROCK))-1
	if floor_y != CAVES.INVALID_FLOOR:
		var clearance: int = caves.ceiling_at(x, z, floor_y) - floor_y
		solid &= ~(((1 << clearance)-1) << (floor_y-BEDROCK))
	return solid

# A single stable wilderness portal per remote island, not a preview
# near the starter castle. Search the actual terrain before publishing.
var portal_sites: Dictionary = {}

func portal_site(index: int) -> Vector3:
	if index<0 or index>=islands.size(): return Vector3.INF
	if portal_sites.has(index): return portal_sites[index]
	var island: Dictionary = islands[index]
	var center: Vector2i = island.center
	var candidates: Array[Vector2i] = []
	var radius: int = floori(float(island.radius))-6
	for dz in range(-radius,radius+1):
		for dx in range(-radius,radius+1):
			var distance: int = dx*dx+dz*dz
			if distance<100 or distance>radius*radius: continue
			var p := center+Vector2i(dx,dz)
			# Entire plinth and both approaches must belong to its chunk.
			if posmod(p.x,12)<3 or posmod(p.x,12)>9 or posmod(p.y,12)<3 or posmod(p.y,12)>8: continue
			candidates.append(p)
	candidates.sort_custom(func(a:Vector2i,b:Vector2i)->bool:
		var da: int = absi(a.distance_squared_to(center)-324)
		var db: int = absi(b.distance_squared_to(center)-324)
		if da!=db: return da<db
		if a.x!=b.x: return a.x<b.x
		return a.y<b.y
	)
	# Compact monuments use the same portal art and dungeon identity.
	# The full six-block-wide plinth was impossible on island 1's hills.
	for p:Vector2i in candidates:
		var h: int = height_at(p.x,p.y)
		if h<=SEA_LEVEL+0.4 or margin_at(p.x+0.5,p.y+0.5)<6.0: continue
		var valid: bool = true
		for dx in range(-1,2):
			for dz in range(-1,2):
				var x: int = p.x+dx
				var z: int = p.y+dz
				if height_at(x,z)!=h or margin_at(x+0.5,z+0.5)<5.0 or caves.has_cave(x,z):
					valid=false
					break
			if not valid: break
		if not valid: continue
		var approach: bool = false
		for side:int in [-1,1]:
			var z: int = p.y+side*2
			if margin_at(p.x+0.5,z+0.5)>=5.0 and not caves.has_cave(p.x,z) and absi(height_at(p.x,z)-h)<=1:
				approach=true
		if not approach: continue
		portal_sites[index]=Vector3(p.x+0.5,h+0.055,p.y+0.5)
		return portal_sites[index]
	portal_sites[index]=Vector3.INF
	return Vector3.INF

func plan_trails(index:int,protected:Dictionary={},include_portal:bool=false) -> void:
	if road_regions.has(index): return
	var targets:Dictionary={}
	if index<caves.entrances.size():
		var at:Vector3=caves.entrances[index]
		targets["island_%d_cave"%index]=Vector2i(floori(at.x),floori(at.z))
	if index==1 and caves.natural!=null:
		targets["natural_cave_mouth"]=caves.natural.approach
		targets["natural_sinkhole_rim"]=caves.natural.rim
	if include_portal:
		var site: Vector3 = portal_site(index)
		if site.is_finite(): targets["island_%d_portal"%index]=Vector2i(floori(site.x),floori(site.z))
	var proposal:Dictionary=PATHS.plan(self,index,targets,protected)
	planned_roads.merge(proposal.roads)
	planned_routes.merge(proposal.routes)
	road_regions[index]=true

func road_tile(x:int,y:int,z:int)->int:
	if planned_roads.get(Vector2i(x,z),-99999)!=y+1: return -1
	if margin_at(x+0.5,z+0.5)<5.0: return -1
	return 5 if posmod(x*137+z*113,17)<13 else 6

func top_tile(x: int, z: int) -> int:
	var margin: float = margin_at(float(x) + 0.5, float(z) + 0.5)
	if margin < 2.0:
		return 17 # Wet sand
	if margin < 5.0:
		return 16 # Dry sand
	var road:int=road_tile(x,height_at(x,z)-1,z)
	if road>=0: return road
	if height_at(x, z) > 11:
		return 4 # Bare mountain rock
	return 0 # Grass

func chunk_near_land(chunk_x: int, chunk_z: int, chunk_size: int) -> bool:
	var center := Vector2(float(chunk_x) + float(chunk_size) * 0.5,
		float(chunk_z) + float(chunk_size) * 0.5)
	for island in islands:
		var at: Vector2i = island["center"]
		if center.distance_to(Vector2(at.x, at.y)) <= float(island["radius"]) + float(chunk_size):
			return true
	return false

func near_island(point: Vector3, padding: float = 70.0) -> bool:
	for island in islands:
		var c: Vector2i = island["center"]
		if Vector2(point.x - c.x, point.z - c.y).length() < float(island["radius"]) + padding:
			return true
	return false

func map_cell_at(x: int, z: int) -> Dictionary:
	var height: int = height_at(x, z)
	var land: bool = height > BEDROCK
	return {"height": float(height) if land else SEA_LEVEL,
		"ground_height": float(height) if land else -5.0,
		"ground_tile": top_tile(x, z) if land else 4,
		"zone": "inland" if land else "water"}
