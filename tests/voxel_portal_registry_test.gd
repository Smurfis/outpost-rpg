extends SceneTree
const PORTALS=preload("res://scripts/world/native_portal_registry.gd")
const HUB=preload("res://scripts/world/voxel_outpost_portal_profile.gd")
const CATALOG=preload("res://scripts/world/voxel_block_catalog.gd")
const RARITY=preload("res://scripts/dungeons/dungeon_rarity.gd")

func _initialize()->void:
	var ok:=true
	var seen:Dictionary={}
	var occupied:Dictionary={}
	for row:Dictionary in PORTALS.DESTINATIONS:
		var id:String=row.id
		var tier:int=row.tier
		var center:Vector3i=row.center
		ok=ok and not seen.has(id) and PORTALS.stars(tier).length()==tier+1 and PORTALS.tint(tier)==RARITY.color(tier)
		seen[id]=true
		ok=ok and HUB.hub_voxel(center+Vector3i.UP)==CATALOG.AIR
		ok=ok and PORTALS.available(row,true)==(id=="goblin_approach") and not PORTALS.available(row,false)
		for x in range(-PORTALS.half_width(row),PORTALS.half_width(row)+1):
			for y in range(PORTALS.roof(row)+1):
				var p:=center+Vector3i(x,y,0)
				ok=ok and HUB.protected_cell(p) and not occupied.has(p)
				occupied[p]=true
				if PORTALS.shell_at(row,p):
					ok=ok and HUB.hub_voxel(p)>0
	ok=ok and seen.size()==5 and PORTALS.roof(PORTALS.by_id("ember_crown"))>PORTALS.roof(PORTALS.by_id("goblin_approach"))
	if not ok:
		push_error("VOXEL PORTAL REGISTRY TEST FAILED")
		quit(1)
		return
	print("VOXEL PORTAL REGISTRY TEST PASS")
	quit(0)
