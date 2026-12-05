extends RefCounted
## Older saves and rewards use "coins" for copper; preserve them unchanged.
static func balance(inventory: Dictionary, denomination: String) -> int:
	var amount: int = maxi(0, int(inventory.get(denomination, 0)))
	if denomination == "copper":
		amount += maxi(0, int(inventory.get("coins", 0)))
	return amount
