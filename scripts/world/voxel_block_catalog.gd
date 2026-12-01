extends RefCounted
## Stable IDs in the existing SQLite worlds. Never reorder or reuse these IDs.
## Shape and physical behaviour are independent of material/tool suitability.
const AIR := 0
const STONE := 1
const WOOD := 2
const SAND := 3
const DIRT := 4
const GRASS := 15
const COAL_ORE := 16
const IRON_ORE := 17
const COPPER_ORE := 18
const LOG := 19
const LEAVES := 20
# Legacy city material IDs 0..6 are mapped to distinct native IDs 21..27.
const CITY_IDS := [21,22,23,24,25,26,27]
const CITY_COLORS := ["#777363","#a4a192","#858782","#555b59","#795538","#627e47","#98613d"]
const CITY_MATERIALS := [STONE,STONE,STONE,STONE,WOOD,LEAVES,WOOD]
const CITY_NAMES := ["City ground","Paving","Masonry","Foundation","Timber","City foliage","Roof trim"]
const ORE_IDS := [COAL_ORE, IRON_ORE, COPPER_ORE]
const INVENTORY_IDS := [STONE, WOOD, SAND, DIRT, COAL_ORE, IRON_ORE, COPPER_ORE, LEAVES]
const IDS := [STONE, WOOD, SAND, DIRT]
# Append-only native model IDs. Ramp orientation 0 rises toward +Z,
# then +X, -Z, -X. Slabs are lower half cells.
const MODEL_IDS := [1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, GRASS, COAL_ORE, IRON_ORE, COPPER_ORE, LOG, LEAVES, 21,22,23,24,25,26,27]
const BLOCKS := {
	STONE: {"name": "Stone", "hardness": 2.4, "tool": "pickaxe", "color": Color("#819368"), "shape": "cube", "gravity": false},
	WOOD: {"name": "Wood", "hardness": 1.3, "tool": "axe", "color": Color("#ba8c56"), "shape": "cube", "gravity": false},
	SAND: {"name": "Sand", "hardness": 0.5, "tool": "", "color": Color("#dfc18a"), "shape": "cube", "gravity": true},
	DIRT: {"name": "Dirt", "hardness": 0.8, "tool": "", "color": Color("#8b6546"), "shape": "cube", "gravity": false},
	COAL_ORE: {"name": "Coal ore", "hardness": 3.2, "tool": "pickaxe", "color": Color("#41454b"), "shape": "cube", "gravity": false},
	IRON_ORE: {"name": "Iron ore", "hardness": 4.5, "tool": "pickaxe", "color": Color("#a78c7b"), "shape": "cube", "gravity": false},
	COPPER_ORE: {"name": "Copper ore", "hardness": 3.6, "tool": "pickaxe", "color": Color("#bc7650"), "shape": "cube", "gravity": false},
	LEAVES: {"name": "Leaves", "hardness": 0.25, "tool": "", "color": Color("#477638"), "shape": "cube", "gravity": false}
}

static func is_placeable(id: int) -> bool:
	return id in MODEL_IDS

static func display_name(id: int) -> String:
	if id in CITY_IDS:
		return CITY_NAMES[id-21]
	if id == GRASS:
		return "Grass soil"
	if id == LOG:
		return "Tree log"
	var name := str(BLOCKS.get(material_id(id), {}).get("name", "Unknown"))
	return name if shape(id) == "cube" else name + (" slab" if shape(id) == "slab" else " ramp")

static func hardness(id: int) -> float:
	return float(BLOCKS.get(material_id(id), {}).get("hardness", 0.0))

static func tint(id: int) -> Color:
	if id in CITY_IDS:
		return Color(CITY_COLORS[id-21])
	if id == GRASS:
		return Color("#71944c")
	if id == LOG:
		return Color("#795735")
	return BLOCKS.get(material_id(id), {}).get("color", Color.WHITE)

static func preferred_tool(id: int) -> String:
	return str(BLOCKS.get(material_id(id), {}).get("tool", ""))

static func choose_tool(id: int, smart: bool, available: Dictionary) -> String:
	var preferred := preferred_tool(id)
	return preferred if smart and not preferred.is_empty() and float(available.get(preferred, 0.0)) > 0.0 else ""

static func power(id: int, equipped: String, available: Dictionary) -> float:
	if equipped.is_empty() or equipped != preferred_tool(id):
		return 1.0
	return maxf(1.0, float(available.get(equipped, 0.0)))

## Read the existing Outpost equipment slot names. The caller owns inventory
## and balancing; this adapter never invents a tool the player does not own.
static func available_tools(equipment: Dictionary, inventory: Dictionary, powers: Dictionary) -> Dictionary:
	var result := {}
	for tool_id in ["axe", "pickaxe"]:
		var slot := "tool_wood" if tool_id == "axe" else "tool_mining"
		if str(equipment.get(slot, "")) == tool_id and int(inventory.get(tool_id, 0)) > 0:
			var value := float(powers.get(tool_id, 0.0))
			if value > 0.0:
				result[tool_id] = value
	return result

static func has_gravity(id: int) -> bool:
	return bool(BLOCKS.get(material_id(id), {}).get("gravity", false))

static func material_id(id: int) -> int:
	if id in CITY_IDS:
		return CITY_MATERIALS[id-21]
	if id == LOG:
		return WOOD
	if id == GRASS:
		return DIRT
	if id >= 5 and id <= 9:
		return STONE
	if id >= 10 and id <= 14:
		return WOOD
	return id

static func shape(id: int) -> String:
	if id == 9 or id == 14:
		return "slab"
	if id >= 5 and id <= 14:
		return "ramp"
	return "cube"

static func orientation(id: int) -> int:
	return (id - 5) % 5 if shape(id) == "ramp" else 0

static func model_id(material: int, form: String, rotation: int) -> int:
	if material not in [STONE, WOOD] or form == "cube":
		return material
	var start := 5 if material == STONE else 10
	if form == "ramp":
		return start + posmod(rotation, 4)
	if form == "slab":
		return start + 4
	return material

static func full_support(id: int) -> bool:
	return is_placeable(id) and shape(id) == "cube"

static func surface_height(id: int, local_x: float, local_z: float) -> float:
	if not is_placeable(id):
		return 0.0
	match shape(id):
		"slab": return 0.5
		"ramp":
			match orientation(id):
				0: return clampf(local_z, 0.0, 1.0)
				1: return clampf(local_x, 0.0, 1.0)
				2: return 1.0 - clampf(local_z, 0.0, 1.0)
				3: return 1.0 - clampf(local_x, 0.0, 1.0)
	return 1.0

static func is_ore(id: int) -> bool:
	return id in ORE_IDS

## Command names are append-only, aligned with the persistent native IDs.
const COMMAND_KEYS := ["air","stone","wood","sand","dirt","stone_ramp_z_pos","stone_ramp_x_pos","stone_ramp_z_neg","stone_ramp_x_neg","stone_slab","wood_ramp_z_pos","wood_ramp_x_pos","wood_ramp_z_neg","wood_ramp_x_neg","wood_slab","grass","coal_ore","iron_ore","copper_ore","log","leaves","city_ground","paving","masonry","foundation","timber","city_foliage","roof_trim"]

static func command_key(id:int)->String:
	return "outpost:"+COMMAND_KEYS[id] if id>=0 and id<COMMAND_KEYS.size() else "unknown"

static func command_id(raw:String)->int:
	var key:=raw.strip_edges().to_lower().trim_prefix("outpost:")
	if key.is_valid_int():
		var id:=key.to_int()
		return id if id>=0 and id<COMMAND_KEYS.size() else -1
	return COMMAND_KEYS.find(key)
