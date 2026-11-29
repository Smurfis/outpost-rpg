extends RefCounted
## Global terrain columns, deterministic trees and exact chunk address helpers.
const Geography = preload("res://scripts/world/world_geography.gd")
const SIZE := 16
const SEA := -2
const COLORS := {"ocean":Color("#526b73"),"coast":Color("#cabb88"),"grassland":Color("#8eae63"),"forest":Color("#608b4e"),"dense_forest":Color("#416c42"),"desert":Color("#dcb678"),"mountains":Color("#8f8a83"),"snowy_highlands":Color("#e4edf0"),"tundra":Color("#a0b6aa")}
var geography := Geography.new()

func _init(seed_value: int = 64012) -> void:
	geography = Geography.new(seed_value)

func chunk_at(x: int,z: int) -> Array[int]:
	return [geography.cell_at(x,SIZE),geography.cell_at(z,SIZE)]

func chunk_key(cx: int,cz: int) -> String:
	return "%d:%d" % [cx,cz]

func column(x: int,z: int) -> Dictionary:
	var data: Dictionary = geography.sample(x,z)
	var h: int = data["height"]
	if data["biome"] != "ocean":
		# Small-scale relief, tapered off at the shoreline.
		var inland := smoothstep(0.505,0.62,float(data["land_signal"]))
		h += roundi((geography.field(x,z,24,"local_terrain")-0.5)*5.0*inland)
		if data["biome"] == "desert":
			var wave := geography.field(x,z,12,"dune_detail")
			h += roundi(wave*float(data["dunes"])*4.0)
	data["height"] = h
	return data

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
	match str(data["biome"]):
		"grassland","forest","dense_forest":
			return base.lerp(Color("#b2a367"),(1.0-moisture)*0.23).lerp(Color("#385c44"),moisture*0.13)
		"desert": return base.lerp(Color("#b88048"),temperature*0.24)
		"mountains": return base.lerp(Color("#626d78"),clampf(float(data["height"])/80.0,0.0,1.0)*0.32)
		"tundra","snowy_highlands": return base.lerp(Color("#c7dae0"),(1.0-temperature)*0.25)
	return base

func side_color(data: Dictionary) -> Color:
	match str(data["biome"]):
		"desert","coast": return color_at(data).darkened(0.17)
		"mountains","snowy_highlands","tundra": return Color("#73747b")
		"ocean": return Color("#52616b")
	return Color("#796044").lerp(Color("#544638"),clampf(float(data["moisture"]),0.0,1.0))
