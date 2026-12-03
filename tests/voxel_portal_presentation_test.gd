extends SceneTree
const ART=preload("res://scripts/world/native_portal_art.gd")
const REGISTRY=preload("res://scripts/world/native_portal_registry.gd")
const PANEL=preload("res://scripts/ui/native_portal_entry.gd")
const FX=preload("res://scripts/world/native_portal_channel_fx.gd")
const PORTAL=preload("res://scripts/dungeons/dungeon_portal.gd")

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
			var sibling:=ART.new()
			node.add_child(sibling)
			sibling.setup(row,REGISTRY.available(row,true),conservative)
			ok=ok and variant.get_child(0).mesh==sibling.get_child(0).mesh and variant.get_child(1).mesh==sibling.get_child(1).mesh and variant.get_child(1).material_override==sibling.get_child(1).material_override
			ok=ok and variant.get_child(1).material_override is ShaderMaterial
			sibling.free()
			variant.free()
		var frame:=ART.frame_mesh(row)
		ok=ok and frame.surface_get_array_len(0)<2200
		var vertices:PackedVector3Array=frame.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
		var back:=false
		var front:=false
		for vertex:Vector3 in vertices:
			if vertex.z<0.50: back=true
			if vertex.z>0.60: front=true
		ok=ok and back and front
		node.free()
	var camera:=Camera3D.new()
	root.add_child(camera)
	camera.projection=Camera3D.PROJECTION_ORTHOGONAL
	camera.rotation.y=PI/2
	camera.current=true
	var anchor:=Node3D.new()
	root.add_child(anchor)
	anchor.position=Vector3(3,0,4)
	var rotating:=ART.new()
	anchor.add_child(rotating)
	rotating.setup(REGISTRY.by_id("goblin_approach"),true)
	var trigger:=CollisionShape3D.new()
	anchor.add_child(trigger)
	rotating.interaction_shape=trigger
	var start:=rotating.global_position
	rotating._process(0.05)
	ok=ok and rotating.rotation.y>0.0 and rotating.rotation.y<PI/2 and is_equal_approx(trigger.rotation.y,rotating.rotation.y)
	for i in 30: rotating._process(0.05)
	ok=ok and absf(angle_difference(rotating.rotation.y,PI/2))<0.001 and rotating.global_position.is_equal_approx(start) and is_zero_approx(rotating.rotation.x) and is_zero_approx(rotating.rotation.z)
	root.set_meta("outpost_classic_restoration",true)
	var actual:=PORTAL.new()
	root.add_child(actual)
	actual.configure("test:0","test",2)
	var actual_art:=actual.get_node("RarityOvalPortal") as Node3D
	for i in 30: actual_art._process(0.05)
	await physics_frame
	await physics_frame
	var query:=PhysicsRayQueryParameters3D.create(Vector3(10,2.5,0),Vector3(-10,2.5,0),8)
	query.collide_with_areas=true
	var hit:=root.world_3d.direct_space_state.intersect_ray(query)
	ok=ok and not hit.is_empty() and hit.get("collider")==actual and actual.entrance_id=="test:0"
	actual.free()
	root.remove_meta("outpost_classic_restoration")
	camera.free()
	anchor.free()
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
