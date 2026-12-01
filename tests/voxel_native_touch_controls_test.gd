extends SceneTree
const TOUCH=preload("res://scripts/ui/native_touch_controls.gd")

class FakeWorld extends Node:
	var touch_edge_guard:=false
	var build_mode:=false
	var notice:=""
	var mine:=false
	var actions: Array[String]=[]
	func touch_mining(held: bool) -> void:
		mine=held
	func queue_touch_action(action: String) -> void:
		actions.append(action)

func _initialize() -> void:
	call_deferred("_run")

func _touch(index: int,at: Vector2,pressed: bool) -> InputEventScreenTouch:
	var event:=InputEventScreenTouch.new()
	event.index=index
	event.position=at
	event.pressed=pressed
	return event

func _run() -> void:
	var world:=FakeWorld.new()
	root.add_child(world)
	var controls:=TOUCH.new()
	controls.setup(world)
	world.add_child(controls)
	controls.size=Vector2(800,360)
	controls._layout()
	var ok:=controls.handle_event(_touch(0,controls.stick_center+Vector2(30,0),true))
	ok=ok and controls.movement.x>0.4
	controls.set_aim(Vector2(400,180))
	var ok_buttons:=controls.buttons.size()==4 and not controls.buttons.has("mine") and not controls.buttons.has("place")
	var drag:=InputEventScreenDrag.new()
	drag.index=0
	drag.position=controls.stick_center+Vector2(0,-40)
	ok=ok and ok_buttons and controls.handle_event(drag) and controls.movement.y<0.0
	var material_at:Vector2=controls.buttons.material.get_center()
	ok=ok and controls.handle_event(_touch(1,material_at,true)) and world.actions.is_empty() and controls.joystick_finger==0
	ok=ok and controls.handle_event(_touch(1,material_at,false)) and world.actions==["material"]
	ok=ok and controls.handle_event(_touch(2,material_at,true))
	controls._process(0.5)
	ok=ok and controls.bridge_held()
	ok=ok and controls.handle_event(_touch(2,material_at,false)) and not controls.bridge_held() and world.actions==["material"]
	ok=ok and controls.handle_event(_touch(0,controls.stick_center,false)) and controls.movement==Vector2.ZERO
	var shield_at:Vector2=controls.buttons.shield.get_center()
	ok=ok and controls.handle_event(_touch(3,shield_at,true)) and controls.shield_finger==3
	controls.reset()
	controls.set_travel_mode(true)
	var up_at:Vector2=controls.buttons.ascend.get_center()
	ok=ok and controls.handle_event(_touch(5,up_at,true)) and controls.travel_vertical()==1.0
	ok=ok and controls.handle_event(_touch(5,up_at,false)) and controls.travel_vertical()==0.0
	controls.set_travel_mode(false)
	ok=ok and controls.buttons.has("material") and controls.buttons.size()==4
	ok=ok and controls.shield_finger==-1 and controls.joystick_finger==-1 and not controls.aim_valid
	if not ok:
		push_error("VOXEL NATIVE TOUCH CONTROLS TEST FAILED")
		quit(1)
		return
	print("VOXEL NATIVE TOUCH CONTROLS TEST PASS")
	quit(0)
