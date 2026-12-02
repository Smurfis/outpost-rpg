extends RefCounted
## Global terrain columns, deterministic trees and exact chunk address helpers.
const CAMPS=preload("res://scripts/world/procedural_goblin_camp.gd")
const Geography = preload("res://scripts/world/world_geography.gd")
const UNDERGROUND = preload("res://scripts/world/continental_mountain_site.gd")
const SIZE := 16
const SEA := -2
const COLORS := {"ocean":Color("#526b73"),"coast":Color("#cabb88"),"grassland":Color("#66954d"),"forest":Color("#47794a"),"dense_forest":Color("#2b5039"),"desert":Color("#d4ab6c"),"mountains":Color("#82878d"),"snowy_highlands":Color("#d1e2ed"),"tundra":Color("#a0b6aa")}
# The live Outpost profile places the protected starter island beside a
# mainland coast instead of the seed's deep-ocean origin. The preview's
# original global addresses remain unchanged.
const OUTPOST_PROFILE_V1 := "outpost_coastal_v1"
const OUTPOST_PROFILE := "outpost_coastal_v2"
const UNDERGROUND_PROFILE := "outpost_underground_v1"
const OUTPOST_OFFSET := Vector2i(6528,-2944)
const HOME_HALF := 96
var geography := Geography.new()
var profile := ""
var legacy_ocean_half:int=HOME_HALF
var underground_site: UNDERGROUND
# Each generator instance is thread-private. Reuse immutable horizontal
# columns for vertical sections, bounded to 16 horizontal tiles.
const COLUMN_CACHE_LIMIT:=16
var _section_columns:Dictionary={}
var _section_order:Array[String]=[]
var camps_enabled:bool=false
var _camp_plans:Dictionary={}
var _camp_order:Array[String]=[]

func _init(seed_value: int = 64012, terrain_profile: String = "") -> void:
	geography = Geography.new(seed_value)
	profile = terrain_profile
	camps_enabled=profile==UNDERGROUND_PROFILE and OS.get_environment("OUTPOST_PROCEDURAL_CAMPS")=="1"
	if profile == UNDERGROUND_PROFILE: underground_site = UNDERGROUND.new()

func camp_plan_at(rx:int,rz:int)->Dictionary:
	if not camps_enabled: return {}
	var key:String="%d:%d" % [rx,rz]
	if _camp_plans.has(key):
		_camp_order.erase(key)
		_camp_order.append(key)
		return _camp_plans[key]
	if _camp_order.size()>=64: _camp_plans.erase(_camp_order.pop_front())
	_camp_order.append(key)
	var plan:Dictionary=CAMPS.plan(self,rx,rz)
	_camp_plans[key]=plan
	return plan

func camp_at(x:int,z:int)->Dictionary:
	return camp_plan_at(geography.cell_at(x,CAMPS.SPACING),geography.cell_at(z,CAMPS.SPACING))

func camp_overlaps(x:int,z:int,padding:int=0)->bool:
	return CAMPS.overlaps(camp_at(x,z),x,z,padding)

func chunk_at(x: int,z: int) -> Array[int]:
	return [geography.cell_at(x,SIZE),geography.cell_at(z,SIZE)]

func chunk_key(cx: int,cz: int) -> String:
	return "%d:%d" % [cx,cz]

func is_outpost_profile() -> bool:
	return profile in [OUTPOST_PROFILE,OUTPOST_PROFILE_V1,UNDERGROUND_PROFILE]

func has_v2_relief() -> bool:
	return profile in [OUTPOST_PROFILE,UNDERGROUND_PROFILE]

func column(x: int,z: int) -> Dictionary:
	var gx := x + (OUTPOST_OFFSET.x if is_outpost_profile() else 0)
	var gz := z + (OUTPOST_OFFSET.y if is_outpost_profile() else 0)
	var data: Dictionary = geography.sample(gx,gz)
	var h: int = data["height"]
	var local_detail := 0.5
	if data["biome"] != "ocean":
		# Small-scale relief, tapered off at the shoreline.
		var inland := smoothstep(0.505,0.62,float(data["land_signal"]))
		local_detail = geography.field(gx,gz,24,"local_terrain")
		h += roundi((local_detail-0.5)*5.0*inland)
		if data["biome"] == "desert":
			var wave := geography.field(gx,gz,12,"dune_detail")
			h += roundi(wave*float(data["dunes"])*4.0)
	if has_v2_relief() and data.biome != "ocean":
		# Regional relief is continuous across voxel and chunk boundaries.
		# Coast remains low; inland has rolling hills, cut valleys, and
		# stronger ridges in highland regions rather than noisy spike walls.
		var inland := smoothstep(0.505,0.69,float(data.land_signal))
		var hills := geography.field(gx,gz,112,"landscape_hills")
		var valley := absf(2.0*geography.field(gx,gz,224,"landscape_valleys")-1.0)
		var ridge := pow(1.0-absf(2.0*geography.field(gx,gz,144,"landscape_ridges")-1.0),3.0)
		var highlands := smoothstep(0.45,0.78,geography.field(gx,gz,768,"mountains"))
		if data.biome == "desert":
			var crest := 1.0-absf(2.0*geography.field(gx,gz,48,"dune_crests")-1.0)
			h += roundi(inland*(hills*7.0+crest*8.0))
		else:
			h += roundi(inland*(hills*17.0-valley*7.0+highlands*ridge*25.0))
		if h >= 43:
			data.biome = "snowy_highlands" if float(data.temperature)-maxf(float(h)-18.0,0.0)*0.004<0.30 else "mountains"
			data.architecture = "dwarven"
			data.canopy = 0.12
	if is_outpost_profile():
		# Taper the ocean shelf to the old island's submerged boundary. The
		# blending ring is terrain, not a separate platform or solid wall.
		if data.biome == "ocean":
			h = roundi(lerpf(-7.0,-3.0,smoothstep(0.44,0.48,float(data.land_signal))))
		# Square ownership matches contains(): the negative edge is
		# inclusive and the positive edge is exclusive. Start the mainland
		# submerged at that exact seam, then blend into its existing biome.
		var distance := float(maxi(maxi(-x-1,x),maxi(-z-1,z))) if legacy_ocean_half>HOME_HALF else float(maxi(absi(x),absi(z)))
		var coast_end:float=float(legacy_ocean_half+64)
		var blend := smoothstep(float(legacy_ocean_half),coast_end,distance)
		h = roundi(lerpf(-5.0,float(h),blend))
		if h < -2:
			data.biome = "ocean"
			data.architecture = "none"
			data.canopy = 0.0
		elif distance < coast_end:
			data.biome = "coast"
			data.architecture = "coastal"
			data.canopy = 0.0
	if profile == UNDERGROUND_PROFILE:
		var raised := UNDERGROUND.height_at(h,x,z)
		if raised > h:
			h = raised
			if h >= 43:
				data.biome = "mountains"
				data.architecture = "dwarven"
				data.canopy = 0.0
	data["height"] = h
	# Palette only: exact global coordinates keep colour continuous across chunks.
	data["palette_region"] = float(data["moisture"])*0.55+float(data["land_signal"])*0.25+float(data["temperature"])*0.20
	data["palette_patch"] = float(data["ridge"])*0.60+local_detail*0.40
	return data

func section_columns(sx:int,sz:int)->Array:
	# Exact keys avoid aliasing columns separated by 2^32 sections.
	var key:String=chunk_key(sx,sz)
	if _section_columns.has(key):
		_section_order.erase(key)
		_section_order.append(key)
		return _section_columns[key]
	var rows:Array=[]
	for z in SIZE:
		for x in SIZE:
			rows.append(column(sx*SIZE+x,sz*SIZE+z))
	if _section_order.size()>=COLUMN_CACHE_LIMIT:
		_section_columns.erase(_section_order.pop_front())
	_section_order.append(key)
	_section_columns[key]=rows
	return rows

func tree_at(x: int,z: int,data: Dictionary) -> int:
	if int(data["height"]) <= SEA or float(data["canopy"]) <= 0.0: return 0
	# Exactly one candidate per 4x4 lattice cell, no overlaps across chunks.
	var cx: int = geography.cell_at(x,4)
	var cz: int = geography.cell_at(z,4)
	var digest := ("%d:tree:%d:%d" % [geography.world_seed,cx,cz]).sha256_buffer()
	if posmod(x,4) != int(digest[0])%4 or posmod(z,4) != int(digest[1])%4: return 0
	if float(digest[2])/255.0 > float(data["canopy"]): return 0
	return 3+int(digest[3])%4

func site_at(x: int,z: int) -> Dictionary:
	# One stable candidate per 352x352 world cell (4 city-lab regions).
	var rx: int = geography.cell_at(x,352)*4+2
	var rz: int = geography.cell_at(z,352)*4+2
	var sx := rx*88+44
	var sz := rz*88+44
	var data := column(sx,sz)
	var allowed: bool = data["biome"] != "ocean" and int(data["height"]) > SEA+2
	var architecture: String = data["architecture"]
	var digest := ("%d:%d:%d:city-style" % [geography.world_seed,rx,rz]).sha256_buffer()
	if allowed and architecture != "dwarven":
		if data["biome"] in ["desert","tundra"] and int(digest[0])%4==0:
			architecture = "skeletal"
		elif data["biome"] in ["grassland","forest","dense_forest","coast"] and int(digest[0])%3==0:
			architecture = "goblin"
	return {"rx":rx,"rz":rz,"x":sx,"z":sz,"available":allowed,"architecture":architecture,"height":data["height"]}

func color_at(data: Dictionary) -> Color:
	var base: Color = COLORS[data["biome"]]
	var moisture: float = clampf(float(data["moisture"]),0.0,1.0)
	var temperature: float = clampf(float(data["temperature"]),0.0,1.0)
	var region: float = clampf(float(data.get("palette_region",0.5))*0.75+float(data.get("palette_patch",0.5))*0.25,0.0,1.0)
	match str(data["biome"]):
		"grassland":
			return base.lerp(Color("#a9cb75"),region*0.38).lerp(Color("#b2a367"),(1.0-moisture)*0.26)
		"forest","dense_forest":
			return base.lerp(Color("#79a45c"),region*0.29).lerp(Color("#315e43"),moisture*0.10)
		"desert": return base.lerp(Color("#f2dcaa"),region*0.38).lerp(Color("#ac7944"),temperature*0.18)
		"coast": return base.lerp(Color("#e9d9a6"),region*0.30)
		"mountains": return base.lerp(Color("#b6b9ba"),region*0.22).lerp(Color("#515965"),clampf(float(data["height"])/80.0,0.0,1.0)*0.28)
		"tundra","snowy_highlands": return base.lerp(Color("#f5f7ef"),region*0.26).lerp(Color("#839db8"),(1.0-temperature)*0.12)
	return base

func painted_color(data: Dictionary,tone: float) -> Color:
	var base := color_at(data)
	var dark := base
	var light := base
	match str(data["biome"]):
		"grassland":
			dark = Color("#496c39")
			light = Color("#a9cb75")
		"forest","dense_forest":
			dark = Color("#2b5039")
			light = Color("#79a45c")
		"desert":
			dark = Color("#ac7944")
			light = Color("#f2dcaa")
		"coast":
			dark = Color("#b4ab7a")
			light = Color("#e9d9a6")
		"mountains":
			dark = Color("#515965")
			light = Color("#b6b9ba")
		"snowy_highlands","tundra":
			dark = Color("#839db8")
			light = Color("#f5f7ef")
	var weight := clampf((tone-0.5)*1.15,-0.33,0.33)
	return base.lerp(light,weight) if weight >= 0.0 else base.lerp(dark,-weight)

func side_color(data: Dictionary) -> Color:
	match str(data["biome"]):
		"desert","coast": return color_at(data).darkened(0.17)
		"mountains","snowy_highlands","tundra": return Color("#73747b")
		"ocean": return Color("#52616b")
	return Color("#796044").lerp(Color("#544638"),clampf(float(data["moisture"]),0.0,1.0))
