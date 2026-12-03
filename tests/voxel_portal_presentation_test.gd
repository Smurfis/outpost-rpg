extends SceneTree
const ART=preload("res://scripts/world/native_portal_art.gd")
const REGISTRY=preload("res://scripts/world/native_portal_registry.gd")
const PANEL=preload("res://scripts/ui/native_portal_entry.gd")
const FX=preload("res://scripts/world/native_portal_channel_fx.gd")

func _initialize()->void:
	call_deferred("_run")
func _run()->void:
	var ok:=true
	for row:Dictionary in REGISTRY.DESTINATIONS:
		var node:=ART.new()
		root.add_child(node)
		for conservative:bool in [false,true]:
			var variant:=ART.new()
			node.add_child(variant)
			variant.setup(row,REGISTRY.available(row,true),conservative)
			# Frame/stars and energy only; no sword, pedestal or treads.
			ok=ok and variant.get_child_count()==2
			for child:MeshInstance3D in variant.get_children():
				ok=ok and child.mesh!=null and child.mesh.get_surface_count()==1
				ok=ok and child.mesh.get_aabb().position.y>=0.1
			variant.free()
		ok=ok and ART.frame_mesh(row).surface_get_array_len(0)<1200
		node.free()
	var panel:=PANEL.new()
	root.add_child(panel)
	panel.show_destination(REGISTRY.by_id("ember_crown"),false)
	ok=ok and panel.enter_button.disabled and panel.rarity.text.begins_with("★★★★★")
	panel.show_destination(REGISTRY.by_id("goblin_approach"),true)
	ok=ok and not panel.enter_button.disabled and panel.selected_id=="goblin_approach"
	panel.free()
	var rig:=Node3D.new()
	root.add_child(rig)
	var mesh:=MeshInstance3D.new()
	mesh.mesh=BoxMesh.new()
	rig.add_child(mesh)
	var original:=StandardMaterial3D.new()
	mesh.material_overlay=original
	var effect:=FX.new()
	root.add_child(effect)
	effect.setup(rig)
	ok=ok and mesh.material_overlay==effect.overlay
	effect.restore()
	ok=ok and mesh.material_overlay==original
	effect.free()
	rig.free()
	if not ok:
		push_error("VOXEL PORTAL PRESENTATION TEST FAILED")
		quit(1)
		return
	print("VOXEL PORTAL PRESENTATION TEST PASS")
	quit(0)
