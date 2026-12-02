extends Node3D
## Reuse Cyclops cube art; a stack is one mesh, never one physics body per item.
const VISUAL=preload("res://scripts/world/continental_voxel_break_visual.gd")
const MATERIALS={"wood":7,"stone":3,"dirt":2,"grass":1,"sand":4,"snow":5,"leaves":6}
const MERGE_RADIUS:=1.6
const PICKUP_RADIUS:=1.35
const MAX_STACKS:=1024
var game:Node
var stacks:Array[Dictionary]=[]
var clock:=0.0

func setup(owner:Node, saved:Array)->void:
	game=owner
	var extent:int=maxi(1024,int(game.terrain_surface.map_world_half)) if is_instance_valid(game.terrain_surface) else 1024
	for row in saved.slice(0,MAX_STACKS):
		if not row is Array or row.size()!=5 or not row[0] is String or not MATERIALS.has(row[0]):
			continue
		if not row[1] is float and not row[1] is int:
			continue
		if not row[2] is float and not row[2] is int:
			continue
		if not row[3] is float and not row[3] is int:
			continue
		if not row[4] is float and not row[4] is int:
			continue
		var at:=Vector3(row[1],row[2],row[3])
		var amount:=int(row[4])
		if at.is_finite() and absf(at.x)<=extent and absf(at.z)<=extent and absf(at.y)<=128 and amount>0 and amount==row[4]:
			_new_stack(row[0],at,amount)

# The checkpoint always owns logical coordinates. Distant stacks keep
# their receipts but do not acquire an invalid physical transform.
func _scene_at(at:Vector3)->Vector3:
	var mainland:Variant=game.terrain_surface.get("continental_world") if is_instance_valid(game.terrain_surface) else null
	return mainland.scene_position(at) if is_instance_valid(mainland) else at

func serialize()->Array:
	var rows:Array=[]
	for row in stacks:
		var at:Vector3=row.at
		rows.append([row.item,at.x,at.y,at.z,row.amount])
	return rows

func _new_stack(item:String,at:Vector3,amount:int)->void:
	var cube:=VISUAL.cube(MATERIALS[item],0.28)
	cube.name="CollectibleBlockStack"
	add_child(cube)
	var scene_at:Vector3=_scene_at(at)
	cube.visible=scene_at.is_finite()
	if cube.visible: cube.global_position=scene_at
	var label:=Label3D.new()
	label.billboard=BaseMaterial3D.BILLBOARD_ENABLED
	label.font_size=28
	label.pixel_size=0.008
	label.position.y=0.38
	cube.add_child(label)
	var row:Dictionary={"item":item,"at":at,"amount":amount,"node":cube,"label":label,"born":clock}
	stacks.append(row)
	_update_label(row)

func _update_label(row:Dictionary)->void:
	row.label.text="×%d"%int(row.amount) if int(row.amount)>1 else ""

func _merge_target(item:String,at:Vector3)->Dictionary:
	for row in stacks:
		if row.item==item and at.distance_to(row.at)<=MERGE_RADIUS:
			var a:Vector3=_scene_at(at)
			var b:Vector3=_scene_at(row.at)
			if not a.is_finite() or not b.is_finite(): continue
			var ray:=PhysicsRayQueryParameters3D.create(a,b,1)
			if get_world_3d().direct_space_state.intersect_ray(ray).is_empty():
				return row
	return {}

func add_drop(item:String,at:Vector3,amount:int=1)->bool:
	if not MATERIALS.has(item) or amount<=0 or not at.is_finite():
		return false
	var row:=_merge_target(item,at)
	if not row.is_empty():
		row.amount=int(row.amount)+amount
		row.born=clock
		_update_label(row)
		return true
	if stacks.size()>=MAX_STACKS:
		return false
	_new_stack(item,at,amount)
	return true

func _physics_process(delta:float)->void:
	clock+=delta
	if not is_instance_valid(game) or not is_instance_valid(game.hero):
		return
	var dungeon:Node=game.get_node_or_null("Dungeons")
	if dungeon!=null and dungeon.get("active_instance")!=null:
		visible=false
		return
	visible=true
	var changed:=false
	for i in range(stacks.size()-1,-1,-1):
		var row:Dictionary=stacks[i]
		var cube:MeshInstance3D=row.node
		var age:=clock-float(row.born)
		var at:Vector3=row.at
		cube.rotation.y=age*2.2
		var scene_at:Vector3=_scene_at(at)
		cube.visible=scene_at.is_finite()
		if not cube.visible: continue
		cube.global_position=scene_at+Vector3.UP*sin(age*4.0)*0.06
		if age<0.35 or game.hero.global_position.distance_to(scene_at)>PICKUP_RADIUS:
			continue
		var ray:=PhysicsRayQueryParameters3D.create(game.hero.global_position+Vector3.UP*0.6,scene_at,1,[game.hero.get_rid()])
		if not get_world_3d().direct_space_state.intersect_ray(ray).is_empty():
			continue
		var count:int=game.grant_item(row.item,row.amount)
		if count<=0:
			continue
		row.amount=int(row.amount)-count
		if row.amount==0:
			cube.queue_free()
			stacks.remove_at(i)
		else:
			_update_label(row)
		game._show_gather_pickup(scene_at,row.item,count)
		changed=true
	if changed:
		game._save()
		game._refresh_menu()
