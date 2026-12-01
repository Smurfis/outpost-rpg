extends RefCounted
## Stable destination identity, shared by title and world presentation.
## Rarity remains the original loot/dungeon palette, not a new reward table.
const RARITY = preload("res://scripts/dungeons/dungeon_rarity.gd")
const DESTINATIONS := [
	{"id":"goblin_approach","title":"Goblin Mineshaft","tier":0,"class":"minor","center":Vector3i(4,0,-8),"route":"city_approach","description":"Explore the physical descent to the Goblin City."},
	{"id":"verdant_hollow","title":"Verdant Hollow","tier":1,"class":"minor","center":Vector3i(-3,0,-8),"route":"","description":"Woodland expedition — under development."},
	{"id":"sunken_vault","title":"Sunken Vault","tier":2,"class":"minor","center":Vector3i(8,0,-8),"route":"","description":"Flooded ruin — under development."},
	{"id":"shattered_sanctum","title":"Shattered Sanctum","tier":3,"class":"standard","center":Vector3i(11,0,-8),"route":"","description":"Deep ruins — under development."},
	{"id":"ember_crown","title":"Ember Crown","tier":4,"class":"grand","center":Vector3i(-8,0,-8),"route":"","description":"Ancient grand gate — reserved for major expeditions."}
]
static func stars(tier:int)->String:
	return "★".repeat(RARITY.bounded(tier)+1)
static func tint(tier:int)->Color:
	return RARITY.color(tier)
static func by_id(id:String)->Dictionary:
	for row in DESTINATIONS:
		if row.id==id:
			return row.duplicate(true)
	return {}
static func available(row:Dictionary,city:bool)->bool:
	return city and row.get("route","")=="city_approach"
static func half_width(row:Dictionary)->int:
	return 2 if row.get("class")=="grand" else 1
static func roof(row:Dictionary)->int:
	return 5 if row.get("class")=="grand" else 3 if row.get("class")=="standard" else 2
static func shell_at(row:Dictionary,p:Vector3i)->bool:
	var rel:=p-Vector3i(row.center)
	var half:=half_width(row)
	var top:=roof(row)
	return rel.z==0 and absi(rel.x)<=half and rel.y>=0 and rel.y<=top and (absi(rel.x)==half or rel.y==top)
