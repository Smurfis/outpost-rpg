extends RefCounted
## Adapter from native block IDs to the existing Outpost RPG item namespace.
## Copper ore is NOT the legacy copper wallet balance.
const CATALOG = preload("res://scripts/world/voxel_block_catalog.gd")
const CARRY = preload("res://scripts/inventory/carry_capacity.gd")
const QUALITY = preload("res://scripts/crafting/equipment_quality.gd")
const LEVELS = preload("res://scripts/progression/character_levels.gd")
const ITEM_IDS := {1:"stone",2:"wood",3:"sand",4:"dirt",16:"coal",17:"iron",18:"copper_ore",20:"leaves"}
# Frozen v1 transaction recipes, matching data/recipes.json at integration.
# Future recipe changes require a new revision, never reinterpret old commits.
const RECIPES := {
	"axe":{"station":"workbench","ingredients":{"wood":4,"stone":2},"result":"axe","amount":1,"seconds":1.7},
	"pickaxe":{"station":"workbench","ingredients":{"wood":3,"stone":4},"result":"pickaxe","amount":1,"seconds":1.7},
	"iron_ingot":{"station":"forge","ingredients":{"iron":3,"coal":1},"result":"iron_ingot","amount":1,"seconds":2.8},
	"spear":{"station":"workbench","ingredients":{"wood":3,"stone":2},"result":"spear","amount":1,"seconds":2.0},
	"iron_blade":{"station":"forge","ingredients":{"iron_ingot":2,"wood":2},"result":"iron_blade","amount":1,"seconds":3.4},
	"shield":{"station":"workbench","ingredients":{"wood":3,"hide":2},"result":"shield","amount":1,"seconds":2.4}
}
const EXTRA_IDS := ["axe","pickaxe","iron_ingot","spear","iron_blade","shield","hide"]
const TOOL_SLOTS := {"axe":"tool_wood","pickaxe":"tool_mining","spear":"weapon","iron_blade":"weapon","shield":"offhand"}

static func item_id(model: int) -> String:
	return str(ITEM_IDS.get(CATALOG.material_id(model),""))

static func material_id(item: String) -> int:
	for id in ITEM_IDS:
		if ITEM_IDS[id] == item:
			return id
	return 0

static func inventory(counts: Dictionary, extra: Dictionary) -> Dictionary:
	var result := extra.duplicate()
	for id in ITEM_IDS:
		result[ITEM_IDS[id]] = int(counts.get(id,0))
	return result

static func recipe_data_matches(data: Array) -> bool:
	for id in RECIPES:
		var found := false
		for recipe in data:
			if recipe is Dictionary and recipe.get("id") == id:
				var expected: Dictionary = RECIPES[id]
				found = true
				for key in ["station","result"]:
					if recipe.get(key) != expected[key]:
						return false
				if int(recipe.get("amount",0)) != int(expected.amount) or not is_equal_approx(float(recipe.get("seconds",0)),float(expected.seconds)):
					return false
				var ingredients = recipe.get("ingredients")
				if not ingredients is Dictionary or ingredients.size() != expected.ingredients.size():
					return false
				for ingredient in expected.ingredients:
					if int(ingredients.get(ingredient,-1)) != int(expected.ingredients[ingredient]):
						return false
				break
		if not found:
			return false
	return true

static func craft_plan(id: String, counts: Dictionary, extra: Dictionary, allow_reforge: bool = false) -> Dictionary:
	if not RECIPES.has(id):
		return {}
	var recipe: Dictionary = RECIPES[id]
	var result: String = recipe.result
	if TOOL_SLOTS.has(result) and int(extra.get(result,0)) > 0 and not allow_reforge:
		return {}
	var next_counts := counts.duplicate()
	var next_extra := extra.duplicate()
	for ingredient in recipe.ingredients:
		var model := material_id(ingredient)
		var amount: int = recipe.ingredients[ingredient]
		if model != 0:
			if int(next_counts.get(model,0)) < amount:
				return {}
			next_counts[model] -= amount
		else:
			if ingredient not in EXTRA_IDS or int(next_extra.get(ingredient,0)) < amount:
				return {}
			next_extra[ingredient] -= amount
	next_extra[result] = 1 if TOOL_SLOTS.has(result) else int(next_extra.get(result,0))+int(recipe.amount)
	if int(next_extra[result]) > 99 or CARRY.used(inventory(next_counts,next_extra)) > CARRY.BASE_CAPACITY + 0.0001:
		return {}
	return {"counts":next_counts,"extra":next_extra}

static func skill_for(id: int) -> String:
	var item := item_id(id)
	if item == "wood":
		return "woodcutting"
	if item in ["stone","coal","iron","copper_ore"]:
		return "mining"
	return "foraging"

static func can_fit(counts: Dictionary, extra: Dictionary, id: int, amount: int) -> bool:
	var item := item_id(id)
	return not item.is_empty() and CARRY.can_fit(inventory(counts,extra),item,amount)

static func roll_valid(raw: Variant) -> bool:
	if not raw is Dictionary or not raw.has("rarity") or not raw.has("bonuses") or not raw.has("affix") or not raw.has("score"):
		return false
	return QUALITY.sanitise_roll(raw) == raw
